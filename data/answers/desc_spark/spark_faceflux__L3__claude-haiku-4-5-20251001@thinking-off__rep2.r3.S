.globl spark_faceflux

.section .rodata
.align 8

const_1e_99: .double 1e-99
const_1e_36: .double 1e-36
const_13_12: .double 1.08333333333333333333
const_1_4: .double 0.25
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p25: .double 0.25
const_0p1: .double 0.1
const_0p6: .double 0.6
const_0p3: .double 0.3
const_0p5: .double 0.5
const_2: .double 2.0
const_7: .double 7.0
const_11: .double 11.0
const_neg1: .double -1.0
const_5: .double 5.0
const_6: .double 6.0
const_1: .double 1.0
const_3: .double 3.0
const_4: .double 4.0
const_13: .double 13.0

.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q pointer
    # rdx = shock pointer
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux pointer
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %rbx          # rbx = hybrid
    mov %r8, %r15           # r15 = flux
    
    # Save FP arguments on stack
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # ============================================================
    # Main loop over faces (0 to n)
    # ============================================================
    
    xor %r10, %r10          # r10 = f (face index)
    
.face_loop:
    cmp %r12, %r10
    jg .face_done
    
    # Face f is between cells f-1 and f
    mov %r10, %r11
    dec %r11                # r11 = f-1 (left cell)
    mov %r10, %rax          # rax = f (right cell)
    
    # Calculate q array indices for left cell (f-1)
    mov %r11, %rcx
    add $4, %rcx            # rcx = f-1+4
    imul $56, %rcx          # rcx = (f+3)*56 bytes (7 doubles * 8 bytes)
    
    # Calculate q array indices for right cell (f)
    mov %rax, %rdx
    add $4, %rdx            # rdx = f+4
    imul $56, %rdx          # rdx = (f+4)*56 bytes
    
    # Load left state (cell f-1)
    movsd (%r13, %rcx), %xmm4     # rho_L
    movsd 8(%r13, %rcx), %xmm5    # u_L
    movsd 16(%r13, %rcx), %xmm6   # v_L
    movsd 24(%r13, %rcx), %xmm7   # w_L
    movsd 32(%r13, %rcx), %xmm8   # p_L
    movsd 40(%r13, %rcx), %xmm9   # gamma_L
    movsd 48(%r13, %rcx), %xmm10  # e_L
    
    # Load right state (cell f)
    movsd (%r13, %rdx), %xmm11    # rho_R
    movsd 8(%r13, %rdx), %xmm12   # u_R
    movsd 16(%r13, %rdx), %xmm13  # v_R
    movsd 24(%r13, %rdx), %xmm14  # w_R
    movsd 32(%r13, %rdx), %xmm15  # p_R
    movsd 40(%r13, %rdx), %xmm1   # gamma_R (temp)
    movsd 48(%r13, %rdx), %xmm2   # e_R (temp)
    
    # Save state values
    movsd %xmm1, -40(%rbp)  # gamma_R
    movsd %xmm2, -48(%rbp)  # e_R
    
    # Check for tiny/small values
    movsd -8(%rbp), %xmm0   # tiny
    xorpd %xmm1, %xmm1
    
    # Check if rho_L > 0 and >= tiny
    comisd %xmm1, %xmm4
    jbe .zero_flux
    comisd %xmm0, %xmm4
    jb .zero_flux
    
    # Check if rho_R > 0 and >= tiny
    comisd %xmm1, %xmm11
    jbe .zero_flux
    comisd %xmm0, %xmm11
    jb .zero_flux
    
    # Check if p_L > 0 and >= tiny
    comisd %xmm1, %xmm8
    jbe .zero_flux
    comisd %xmm0, %xmm8
    jb .zero_flux
    
    # Check if p_R > 0 and >= tiny
    comisd %xmm1, %xmm15
    jbe .zero_flux
    comisd %xmm0, %xmm15
    jb .zero_flux
    
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -56(%rbp)  # Save c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -40(%rbp), %xmm1
    mulsd %xmm15, %xmm1
    divsd %xmm11, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -64(%rbp)  # Save c_R
    
    # Compute wave speeds
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -56(%rbp), %xmm0
    movsd %xmm5, %xmm2
    subsd %xmm0, %xmm2     # u_L - c_L
    
    movsd -64(%rbp), %xmm0
    movsd %xmm12, %xmm3
    subsd %xmm0, %xmm3     # u_R - c_R
    
    comisd %xmm3, %xmm2
    jbe .sl_is_2
    movsd %xmm3, %xmm2
.sl_is_2:
    movsd %xmm2, -72(%rbp)  # Save SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -56(%rbp), %xmm0
    movsd %xmm5, %xmm2
    addsd %xmm0, %xmm2     # u_L + c_L
    
    movsd -64(%rbp), %xmm0
    movsd %xmm12, %xmm3
    addsd %xmm0, %xmm3     # u_R + c_R
    
    comisd %xmm2, %xmm3
    jbe .sr_is_2
    movsd %xmm3, %xmm2
.sr_is_2:
    movsd %xmm2, -80(%rbp)  # Save SR
    
    # Compute total energies
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + e_L
    movsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0      # u^2
    movsd %xmm6, %xmm1
    fmul %xmm6, %xmm1       # v^2
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm7, %xmm1      # w^2
    addsd %xmm1, %xmm0
    movsd const_0p5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm10, %xmm0
    movsd %xmm0, -88(%rbp)  # Save E_L
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + e_R
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0     # u^2
    movsd %xmm13, %xmm1
    mulsd %xmm13, %xmm1     # v^2
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm14, %xmm1     # w^2
    addsd %xmm1, %xmm0
    movsd const_0p5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    addsd -48(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)  # Save E_R
    
    # Determine which Riemann solver branch
    movsd -72(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    
    comisd %xmm1, %xmm0
    jbe .check_sr
    
    # SL > 0: use left physical flux
    jmp .left_flux
    
.check_sr:
    movsd -80(%rbp), %xmm0  # SR
    comisd %xmm1, %xmm0
    jge .hll_flux
    
    # SR < 0: use right physical flux
    jmp .right_flux
    
.hll_flux:
    # HLL flux
    movsd -72(%rbp), %xmm0  # SL
    movsd -80(%rbp), %xmm1  # SR
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2      # SR - SL
    
    # Left conserved: (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd %xmm4, -104(%rbp)
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm3, -112(%rbp)
    movsd %xmm4, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm3, -120(%rbp)
    movsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm3, -128(%rbp)
    movsd -88(%rbp), %xmm3
    movsd %xmm3, -136(%rbp)
    
    # Right conserved: (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    movsd %xmm11, -144(%rbp)
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3
    movsd %xmm3, -152(%rbp)
    movsd %xmm11, %xmm3
    mulsd %xmm13, %xmm3
    movsd %xmm3, -160(%rbp)
    movsd %xmm11, %xmm3
    mulsd %xmm14, %xmm3
    movsd %xmm3, -168(%rbp)
    movsd -96(%rbp), %xmm3
    movsd %xmm3, -176(%rbp)
    
    # Left physical flux
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3      # rho*u
    movsd %xmm3, -184(%rbp)
    
    movsd %xmm3, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, -192(%rbp)
    
    movsd %xmm3, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -200(%rbp)
    
    movsd %xmm3, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, -208(%rbp)
    
    movsd -88(%rbp), %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -216(%rbp)
    
    # Right physical flux
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3
    
    movsd %xmm3, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm0, -224(%rbp)
    
    movsd %xmm3, %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, -232(%rbp)
    
    movsd %xmm3, %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, -240(%rbp)
    
    movsd -96(%rbp), %xmm0
    addsd %xmm15, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, -248(%rbp)
    
    # Flux = (SR*left_flux - SL*right_flux + SR*SL*(right_cons - left_cons)) / (SR - SL)
    movsd %xmm1, %xmm0
    mulsd -184(%rbp), %xmm0
    movsd -72(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd %xmm1, %xmm3
    mulsd -144(%rbp), %xmm3
    movsd -104(%rbp), %xmm5
    subsd %xmm5, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm0
    
    movsd -72(%rbp), %xmm3
    mulsd -224(%rbp), %xmm3
    subsd %xmm3, %xmm0
    divsd %xmm2, %xmm0
    
    mov %r10, %rax
    imul $40, %rax
    movsd %xmm0, (%r15, %rax)
    
    # Similar for other components... (simplified for now)
    movsd %xmm1, %xmm0
    mulsd -192(%rbp), %xmm0
    movsd -72(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm1, %xmm3
    mulsd -152(%rbp), %xmm3
    movsd -112(%rbp), %xmm5
    subsd %xmm5, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm0
    movsd -72(%rbp), %xmm3
    mulsd -224(%rbp), %xmm3
    subsd %xmm3, %xmm0
    
    movsd -80(%rbp), %xmm3
    subsd -72(%rbp), %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, 8(%r15, %rax)
    
    jmp .next_face
    
.left_flux:
    # Left physical flux: (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0      # rho*u
    movsd %xmm0, (%r15, %rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1
    movsd %xmm1, 8(%r15, %rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, 16(%r15, %rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 24(%r15, %rax)
    
    movsd -88(%rbp), %xmm1
    addsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 32(%r15, %rax)
    
    jmp .add_visc
    
.right_flux:
    # Right physical flux
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0     # rho*u
    movsd %xmm0, (%r15, %rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    movsd %xmm1, 8(%r15, %rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm13, %xmm1
    movsd %xmm1, 16(%r15, %rax)
    
    movsd %xmm0, %xmm1
    mulsd %xmm14, %xmm1
    movsd %xmm1, 24(%r15, %rax)
    
    movsd -96(%rbp), %xmm1
    addsd %xmm15, %xmm1
    mulsd %xmm12, %xmm1
    movsd %xmm1, 32(%r15, %rax)
    
    jmp .add_visc
    
.zero_flux:
    mov %r10, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15, %rax)
    movsd %xmm0, 8(%r15, %rax)
    movsd %xmm0, 16(%r15, %rax)
    movsd %xmm0, 24(%r15, %rax)
    movsd %xmm0, 32(%r15, %rax)
    
.add_visc:
    # Add viscosity: nu = cvisc * max(u_L - u_R, 0)
    movsd -32(%rbp), %xmm0  # cvisc
    xorpd %xmm1, %xmm1
    
    movsd %xmm5, %xmm2
    subsd %xmm12, %xmm2     # u_L - u_R
    comisd %xmm1, %xmm2
    jb .no_visc
    
    mulsd %xmm0, %xmm2      # nu
    
    mov %r10, %rax
    imul $40, %rax
    
    # Add nu * (conserved_L - conserved_R)
    movsd %xmm4, %xmm0
    subsd %xmm11, %xmm0
    mulsd %xmm2, %xmm0
    addsd (%r15, %rax), %xmm0
    movsd %xmm0, (%r15, %rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 8(%r15, %rax), %xmm0
    movsd %xmm0, 8(%r15, %rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 16(%r15, %rax), %xmm0
    movsd %xmm0, 16(%r15, %rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 24(%r15, %rax), %xmm0
    movsd %xmm0, 24(%r15, %rax)
    
    movsd -88(%rbp), %xmm0
    subsd -96(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 32(%r15, %rax), %xmm0
    movsd %xmm0, 32(%r15, %rax)
    
.no_visc:
.next_face:
    inc %r10
    jmp .face_loop
    
.face_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
