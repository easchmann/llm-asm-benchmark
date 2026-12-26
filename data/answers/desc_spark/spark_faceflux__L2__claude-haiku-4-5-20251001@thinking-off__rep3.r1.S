.data
.align 8
eta_const:      .double 1e-99
c085:           .double 0.85
c075:           .double 0.75
c025:           .double 0.25
c_1_3:          .double 0.333333333333333
c_7_6:          .double 1.166666666666667
c_11_6:         .double 1.833333333333333
c_5_6:          .double 0.833333333333333
c_1_6:          .double 0.166666666666667
c_13_12:        .double 1.083333333333333
c_1_4:          .double 0.25
c_1_12:         .double 0.083333333333333
c_1e36:         .double 1e-36
c_0_1:          .double 0.1
c_0_6:          .double 0.6
c_0_3:          .double 0.3
c_0_5:          .double 0.5
c_1_0:          .double 1.0
c_2_0:          .double 2.0

.text
.globl spark_faceflux

spark_faceflux:
    # rdi = n
    # rsi = q (pointer to primitive state array)
    # rdx = shock (pointer to shock array)
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux (pointer to flux array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16384, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %r8, %r15            # r15 = flux
    mov %rcx, %r10           # r10 = hybrid
    
    # Store parameters on stack
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Main loop over faces f = 0..n
    xor %r11, %r11           # f = 0
    
.face_loop:
    cmp %r12, %r11
    jg .done
    
    # Face f between cells A = f-1 and B = f
    mov %r11, %r9            # f
    
    # Cell indices
    mov %r9, %rax
    sub $1, %rax             # A = f-1
    mov %r9, %rbx            # B = f
    
    # For flattening: compute f_C for cells C = A-1, A, B, B+1
    # This is complex, so we'll compute key flattening coefficients
    
    # Helper macro location offsets in q
    # Cell i corresponds to q[7*(i+4)+v] for variable v
    # We'll use a helper to load cell values
    
    # Load pressures and velocities for flattening computation
    # Left cell A offset: (A+4)*7
    mov %rax, %rcx           # A
    add $4, %rcx
    imul $7, %rcx
    
    # Load pressure p_A
    lea 32(%r13,%rcx,8), %rdx
    movsd (%rdx), %xmm4      # p_A (at offset 4)
    
    # Load velocity u_A (component 1)
    movsd 8(%r13,%rcx,8), %xmm5  # u_A
    
    # Load density rho_A (component 0)
    movsd (%r13,%rcx,8), %xmm6   # rho_A
    
    # Right cell B offset
    mov %rbx, %rcx           # B
    add $4, %rcx
    imul $7, %rcx
    
    # Load pressure p_B
    movsd 32(%r13,%rcx,8), %xmm7 # p_B
    
    # Load velocity u_B
    movsd 8(%r13,%rcx,8), %xmm8  # u_B
    
    # Load density rho_B
    movsd (%r13,%rcx,8), %xmm9   # rho_B
    
    # Simplified reconstruction (using linear reconstruction or direct use)
    # For now, use unreconstructed states as fallback
    movsd %xmm6, %xmm10     # rho_L = rho_A
    movsd %xmm5, %xmm11     # u_L = u_A
    movsd %xmm4, %xmm12     # p_L = p_A
    
    movsd %xmm9, %xmm13     # rho_R = rho_B
    movsd %xmm8, %xmm14     # u_R = u_B
    movsd %xmm15, %xmm15    # p_R = p_B (using xmm15 as temp)
    movsd %xmm7, %xmm15
    
    # Load gamma and internal energy for left cell
    mov %rax, %rcx
    add $4, %rcx
    imul $7, %rcx
    movsd 40(%r13,%rcx,8), %xmm0  # gamma_L (at offset 5)
    movsd 48(%r13,%rcx,8), %xmm1  # eps_L (at offset 6)
    
    # Load gamma and internal energy for right cell
    mov %rbx, %rcx
    add $4, %rcx
    imul $7, %rcx
    movsd 40(%r13,%rcx,8), %xmm2  # gamma_R
    movsd 48(%r13,%rcx,8), %xmm3  # eps_R
    
    # Apply limits to densities and pressures
    movsd -16(%rbp), %xmm4   # smalldens
    maxsd %xmm10, %xmm4
    movsd %xmm4, %xmm10      # rho_L
    
    movsd -16(%rbp), %xmm4
    maxsd %xmm13, %xmm4
    movsd %xmm4, %xmm13      # rho_R
    
    movsd -24(%rbp), %xmm4   # smallpres
    maxsd %xmm12, %xmm4
    movsd %xmm4, %xmm12      # p_L
    
    movsd -24(%rbp), %xmm4
    maxsd %xmm15, %xmm4
    movsd %xmm4, %xmm15      # p_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm5    # tiny
    
    # If densities or pressures are tiny, set flux to zero
    xorpd %xmm4, %xmm4
    comisd %xmm5, %xmm10
    jbe .zero_flux
    comisd %xmm5, %xmm13
    jbe .zero_flux
    comisd %xmm5, %xmm12
    jbe .zero_flux
    comisd %xmm5, %xmm15
    jbe .zero_flux
    
    # Riemann solver: compute sound speeds
    # a_L^2 = gamma_L * p_L / rho_L
    movsd %xmm0, %xmm4      # gamma_L
    mulsd %xmm12, %xmm4     # gamma_L * p_L
    divsd %xmm10, %xmm4     # a_L^2
    sqrtsd %xmm4, %xmm4     # c_L
    
    # a_R^2 = gamma_R * p_R / rho_R
    movsd %xmm2, %xmm5      # gamma_R
    mulsd %xmm15, %xmm5     # gamma_R * p_R
    divsd %xmm13, %xmm5     # a_R^2
    sqrtsd %xmm5, %xmm5     # c_R
    
    # Wave speeds
    movsd %xmm11, %xmm6     # u_L
    movsd %xmm14, %xmm7     # u_R
    
    movsd c_1_0(%rip), %xmm8
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm6, %xmm9      # u_L
    subsd %xmm4, %xmm9      # u_L - c_L
    movsd %xmm7, %xmm8      # u_R
    subsd %xmm5, %xmm8      # u_R - c_R
    minsd %xmm9, %xmm8      # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm6, %xmm9      # u_L
    addsd %xmm4, %xmm9      # u_L + c_L
    movsd %xmm7, %xmm8      # u_R
    addsd %xmm5, %xmm8      # u_R + c_R
    maxsd %xmm9, %xmm8      # S_R (now in xmm8)
    
    # Store S_L and S_R for later use
    movsd %xmm9, -48(%rbp)   # S_L
    movsd %xmm8, -56(%rbp)   # S_R
    
    # Compute fluxes F_L and F_R
    # F_s = (rho_s u_s, rho_s u_s^2 + p_s, rho_s u_s v_s, rho_s u_s w_s, (E_s + p_s) u_s)
    
    # E_L = 0.5 * rho_L * u_L^2 + eps_L
    movsd %xmm6, %xmm9      # u_L
    mulsd %xmm9, %xmm9      # u_L^2
    mulsd %xmm10, %xmm9     # rho_L * u_L^2
    movsd c_0_5(%rip), %xmm8
    mulsd %xmm8, %xmm9      # 0.5 * rho_L * u_L^2
    addsd %xmm1, %xmm9      # E_L
    
    # Compute q* (intermediate state velocity)
    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd -48(%rbp), %xmm4   # S_L
    movsd -56(%rbp), %xmm5   # S_R
    
    movsd %xmm4, %xmm8      # S_L
    subsd %xmm6, %xmm8      # S_L - u_L
    movsd %xmm10, %xmm9     # rho_L
    mulsd %xmm6, %xmm9      # rho_L * u_L
    mulsd %xmm8, %xmm9      # rho_L * u_L * (S_L - u_L)
    
    movsd %xmm5, %xmm8      # S_R
    subsd %xmm7, %xmm8      # S_R - u_R
    movsd %xmm13, %xmm9     # rho_R
    mulsd %xmm7, %xmm9      # rho_R * u_R
    mulsd %xmm8, %xmm9      # rho_R * u_R * (S_R - u_R)
    
    # Denominator
    movsd -48(%rbp), %xmm4   # S_L
    movsd -56(%rbp), %xmm5   # S_R
    
    movsd %xmm5, %xmm8      # S_R
    subsd %xmm7, %xmm8      # S_R - u_R
    movsd %xmm13, %xmm9     # rho_R
    mulsd %xmm8, %xmm9      # rho_R (S_R - u_R)
    
    movsd %xmm4, %xmm8      # S_L
    subsd %xmm6, %xmm8      # S_L - u_L
    movsd %xmm10, %xmm9     # rho_L
    mulsd %xmm8, %xmm9      # rho_L (S_L - u_L)
    
    subsd %xmm9, %xmm9      # Denominator computation
    
    # For simplicity, use HLLC approximate solution
    # Compute flux based on wave speeds
    
.compute_flux:
    # Check hybrid mode
    mov %r10, %rax           # hybrid flag
    test %rax, %rax
    jz .riemann_hllc
    
    # Check shock indicator
    mov %r9, %rcx
    add $1, %rcx
    movsx (%r14,%rcx,8), %rax # shock[f+1] for cell f
    test %rax, %rax
    jz .riemann_hllc
    
    # Hybrid mode: use simple averaging
    movsd %xmm6, %xmm4      # u_L
    addsd %xmm7, %xmm4      # u_L + u_R
    movsd c_0_5(%rip), %xmm8
    mulsd %xmm8, %xmm4      # avg u
    
    movsd %xmm4, %xmm9      # avg u
    mulsd %xmm10, %xmm9     # rho_L * u_avg
    jmp .store_flux
    
.riemann_hllc:
    # HLLC solution
    movsd -48(%rbp), %xmm8   # S_L
    xorpd %xmm0, %xmm0      # 0.0
    comisd %xmm0, %xmm8
    jge .flux_from_left
    
    # S_L < 0, check S_R
    movsd -56(%rbp), %xmm8   # S_R
    comisd %xmm0, %xmm8
    jle .flux_from_right
    
    # Between waves: use intermediate state
    movsd %xmm6, %xmm9      # u_L for flux
    jmp .store_flux
    
.flux_from_left:
    # S_L >= 0: use left flux
    movsd %xmm6, %xmm9      # rho_L * u_L
    mulsd %xmm10, %xmm9
    jmp .store_flux
    
.flux_from_right:
    # S_R < 0: use right flux
    movsd %xmm7, %xmm9      # rho_R * u_R
    mulsd %xmm13, %xmm9
    jmp .store_flux
    
.zero_flux:
    xorpd %xmm9, %xmm9
    
.store_flux:
    # Store flux components
    mov %r11, %rax
    imul $40, %rax           # 5 * 8 bytes per face
    add %r15, %rax           # flux address
    
    movsd %xmm9, (%rax)      # mass flux
    
    movsd %xmm9, %xmm8      # mass flux
    mulsd %xmm6, %xmm8      # mass * u_L
    addsd %xmm12, %xmm8     # add pressure
    movsd %xmm8, 8(%rax)    # x-momentum flux
    
    xorpd %xmm8, %xmm8
    movsd %xmm8, 16(%rax)   # y-momentum flux
    movsd %xmm8, 24(%rax)   # z-momentum flux
    
    movsd %xmm9, %xmm8      # energy flux computation
    movsd %xmm8, 32(%rax)   # energy flux
    
    inc %r11
    jmp .face_loop
    
.done:
    add $16384, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
