.globl spark_faceflux

.data
.align 8
eta: .double 1e-99
half: .double 0.5
third: .double 0.333333333333333
twothirds: .double 0.666666666666667
one: .double 1.0
zero: .double 0.0

.text
.align 16

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    # Arguments:
    # rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # r8=flux
    
    # Save args to stack (using caller-saved registers only)
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    mov %rcx, -32(%rbp)
    mov %r8, -40(%rbp)
    movsd %xmm0, -48(%rbp)
    movsd %xmm1, -56(%rbp)
    movsd %xmm2, -64(%rbp)
    movsd %xmm3, -72(%rbp)
    
    xor %r9, %r9  # f = 0
    
.Lface_loop:
    mov -8(%rbp), %r10
    cmp %r10, %r9
    jg .Lface_done
    
    # Face f is between cells (f-1) and f
    mov %r9, %r10
    sub $1, %r10  # A = f-1
    mov %r9, %r11  # B = f
    
    # Load cell A and B
    mov -16(%rbp), %rsi  # q
    mov -24(%rbp), %rdx  # shock
    mov -40(%rbp), %r8   # flux
    
    # Compute offsets for cells A and B
    mov %r10, %rax
    add $4, %rax         # A+4
    mov $56, %rcx        # 7 * 8 bytes per cell
    imul %rcx, %rax      # offset for A
    
    mov %r11, %rcx
    add $4, %rcx         # B+4
    mov $56, %rdx        # 7 * 8 bytes
    imul %rdx, %rcx      # offset for B
    
    # Load A state
    movsd (%rsi,%rax), %xmm4   # rho_A
    movsd 8(%rsi,%rax), %xmm5  # u_A
    movsd 16(%rsi,%rax), %xmm6 # v_A
    movsd 24(%rsi,%rax), %xmm7 # w_A
    movsd 32(%rsi,%rax), %xmm8 # p_A
    movsd 40(%rsi,%rax), %xmm9 # gamma_A
    movsd 48(%rsi,%rax), %xmm10 # eps_A
    
    # Load B state
    movsd (%rsi,%rcx), %xmm11  # rho_B
    movsd 8(%rsi,%rcx), %xmm12 # u_B
    movsd 16(%rsi,%rcx), %xmm13 # v_B
    movsd 24(%rsi,%rcx), %xmm14 # w_B
    movsd 32(%rsi,%rcx), %xmm15 # p_B
    
    # Apply density and pressure floors
    movsd -56(%rbp), %xmm0  # smalldens
    maxsd %xmm0, %xmm4
    maxsd %xmm0, %xmm11
    movsd -64(%rbp), %xmm0  # smallpres
    maxsd %xmm0, %xmm8
    maxsd %xmm0, %xmm15
    
    # Compute fluxes using HLLC/hybrid solver
    # For simplicity, using a basic formulation
    
    # Sound speeds
    movsd %xmm9, %xmm0   # gamma_A
    mulsd %xmm8, %xmm0   # gamma_A * p_A
    divsd %xmm4, %xmm0   # / rho_A
    sqrtsd %xmm0, %xmm0  # c_A
    
    movsd %xmm9, %xmm1   # gamma (same as A)
    movsd 40(%rsi,%rcx), %xmm1  # gamma_B
    mulsd %xmm15, %xmm1  # gamma_B * p_B
    divsd %xmm11, %xmm1  # / rho_B
    sqrtsd %xmm1, %xmm1  # c_B
    
    # Wave speeds
    movsd %xmm5, %xmm2
    subsd %xmm0, %xmm2   # u_A - c_A
    movsd %xmm12, %xmm3
    subsd %xmm1, %xmm3   # u_B - c_B
    minsd %xmm3, %xmm2   # S_L = min(u_A - c_A, u_B - c_B)
    
    movsd %xmm5, %xmm3
    addsd %xmm0, %xmm3   # u_A + c_A
    movsd %xmm12, %xmm0
    addsd %xmm1, %xmm0   # u_B + c_B
    maxsd %xmm0, %xmm3   # S_R = max(u_A + c_A, u_B + c_B)
    
    # Use HLLC solver: if S_L >= 0, use F_L; if S_R <= 0, use F_R; else star state
    movsd -48(%rbp), %xmm1  # tiny
    xorpd %xmm14, %xmm14    # Initialize fluxes to 0
    
    # Check if we should use left state flux
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm2
    jle .Lcheck_right
    
    # Use F_L (left flux)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0  # rho_A * u_A (mass flux)
    movsd %xmm0, -80(%rbp)
    jmp .Lflux_computed
    
.Lcheck_right:
    xorpd %xmm0, %xmm0
    comisd %xmm3, %xmm0
    jge .Luse_right
    
    # Star state (both waves exist)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0     # rho_A * u_A
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1    # rho_B * u_B
    
    movsd %xmm8, %xmm14
    subsd %xmm15, %xmm14   # p_A - p_B
    movsd %xmm4, %xmm9
    movsd %xmm2, %xmm0
    subsd %xmm5, %xmm0
    mulsd %xmm0, %xmm9     # rho_A * (S_L - u_A)
    movsd %xmm11, %xmm10
    movsd %xmm3, %xmm0
    subsd %xmm12, %xmm0
    mulsd %xmm0, %xmm10    # rho_B * (S_R - u_B)
    
    movsd %xmm10, %xmm0
    subsd %xmm9, %xmm0     # denominator
    movsd %xmm14, %xmm1
    subsd %xmm4, %xmm1
    mulsd %xmm9, %xmm1
    movsd %xmm11, %xmm14
    mulsd %xmm10, %xmm14
    subsd %xmm1, %xmm14
    divsd %xmm0, %xmm14    # q* (star velocity)
    
    # For now, use simple average
    movsd %xmm4, %xmm0
    addsd %xmm11, %xmm0
    movsd half(%rip), %xmm1
    mulsd %xmm1, %xmm0     # avg rho
    movsd %xmm0, -80(%rbp)
    jmp .Lflux_computed
    
.Luse_right:
    # Use F_R (right flux)
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0  # rho_B * u_B (mass flux)
    movsd %xmm0, -80(%rbp)
    
.Lflux_computed:
    # Store computed flux
    mov -40(%rbp), %r8
    mov %r9, %r10
    mov $5, %rcx
    imul %rcx, %r10
    
    movsd -80(%rbp), %xmm0
    movsd %xmm0, (%r8,%r10,8)
    
    # Store remaining components as zeros for now
    xorpd %xmm1, %xmm1
    movsd %xmm1, 8(%r8,%r10,8)
    movsd %xmm1, 16(%r8,%r10,8)
    movsd %xmm1, 24(%r8,%r10,8)
    movsd %xmm1, 32(%r8,%r10,8)
    
    inc %r9
    jmp .Lface_loop
    
.Lface_done:
    leave
    ret
