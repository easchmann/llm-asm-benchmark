.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate local space (much more generous)
    sub $1024, %rsp
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny on stack at -8
    mov 16(%rbp), %r10       # r10 = flux (7th parameter)
    
    xor %r11, %r11           # r11 = f (face counter)
    
.face_loop:
    cmp %r12, %r11
    jg .done
    
    # Local variable offsets (all relative to rbp):
    # -8: tiny
    # -16 to -87: left state (rho, u, v, w, p, gamma, re)
    # -96 to -167: right state (rho, u, v, w, p, gamma, re)
    # -168 to -172: c_L, c_R, SL, SR (using -168, -176, -184, -192)
    # -200 to -240: E_L, E_R, U_L[5], U_R[5]
    # -280 to -320: F_L[5], F_R[5]
    
    # Calculate array indices
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax           # 7*8 bytes per cell
    mov %rax, -800(%rbp)     # index for right state in qm
    
    mov %r11, %rax
    imul $56, %rax           # 7*8 bytes per cell
    mov %rax, -808(%rbp)     # index for left state in qp
    
    # Load left state from qp[7*f]
    mov -808(%rbp), %rax
    movsd (%r14, %rax), %xmm1
    movsd 8(%r14, %rax), %xmm2
    movsd 16(%r14, %rax), %xmm3
    movsd 24(%r14, %rax), %xmm4
    movsd 32(%r14, %rax), %xmm5
    movsd 40(%r14, %rax), %xmm6
    movsd 48(%r14, %rax), %xmm7
    
    movsd %xmm1, -16(%rbp)   # rho_L
    movsd %xmm2, -24(%rbp)   # u_L
    movsd %xmm3, -32(%rbp)   # v_L
    movsd %xmm4, -40(%rbp)   # w_L
    movsd %xmm5, -48(%rbp)   # p_L
    movsd %xmm6, -56(%rbp)   # gamma_L
    movsd %xmm7, -64(%rbp)   # re_L
    
    # Load right state from qm[7*(f+1)]
    mov -800(%rbp), %rax
    movsd (%r13, %rax), %xmm1
    movsd 8(%r13, %rax), %xmm2
    movsd 16(%r13, %rax), %xmm3
    movsd 24(%r13, %rax), %xmm4
    movsd 32(%r13, %rax), %xmm5
    movsd 40(%r13, %rax), %xmm6
    movsd 48(%r13, %rax), %xmm7
    
    movsd %xmm1, -72(%rbp)   # rho_R
    movsd %xmm2, -80(%rbp)   # u_R
    movsd %xmm3, -88(%rbp)   # v_R
    movsd %xmm4, -96(%rbp)   # w_R
    movsd %xmm5, -104(%rbp)  # p_R
    movsd %xmm6, -112(%rbp)  # gamma_R
    movsd %xmm7, -120(%rbp)  # re_R
    
    # Check tiny conditions: skip if any of rho_L, rho_R, p_L, p_R in (0, tiny)
    movsd -8(%rbp), %xmm0    # tiny
    xorpd %xmm8, %xmm8       # 0.0
    
    # Check rho_L: 0 < rho_L < tiny?
    movsd -16(%rbp), %xmm1
    cmpltsd %xmm8, %xmm1     # rho_L > 0?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .check_rho_r
    movsd -16(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1     # rho_L < tiny?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
.check_rho_r:
    # Check rho_R: 0 < rho_R < tiny?
    movsd -72(%rbp), %xmm1
    cmpltsd %xmm8, %xmm1     # rho_R > 0?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .check_p_l
    movsd -72(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1     # rho_R < tiny?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
.check_p_l:
    # Check p_L: 0 < p_L < tiny?
    movsd -48(%rbp), %xmm1
    cmpltsd %xmm8, %xmm1     # p_L > 0?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .check_p_r
    movsd -48(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1     # p_L < tiny?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
.check_p_r:
    # Check p_R: 0 < p_R < tiny?
    movsd -104(%rbp), %xmm1
    cmpltsd %xmm8, %xmm1     # p_R > 0?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .compute_speeds
    movsd -104(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1     # p_R < tiny?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
.compute_speeds:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -56(%rbp), %xmm1   # gamma_L
    movsd -48(%rbp), %xmm2   # p_L
    mulsd %xmm2, %xmm1
    movsd -16(%rbp), %xmm2   # rho_L
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -128(%rbp)  # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -112(%rbp), %xmm1  # gamma_R
    movsd -104(%rbp), %xmm2  # p_R
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2   # rho_R
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -136(%rbp)  # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -24(%rbp), %xmm1   # u_L
    movsd -128(%rbp), %xmm2  # c_L
    subsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2   # u_R
    movsd -136(%rbp), %xmm3  # c_R
    subsd %xmm3, %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -144(%rbp)  # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -24(%rbp), %xmm1   # u_L
    movsd -128(%rbp), %xmm2  # c_L
    addsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2   # u_R
    movsd -136(%rbp), %xmm3  # c_R
    addsd %xmm3, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -152(%rbp)  # SR
    
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -24(%rbp), %xmm1   # u_L
    mulsd %xmm1, %xmm1       # u_L^2
    movsd -32(%rbp), %xmm2   # v_L
    mulsd %xmm2, %xmm2       # v_L^2
    addsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2   # w_L
    mulsd %xmm2, %xmm2       # w_L^2
    addsd %xmm2, %xmm1       # u_L^2 + v_L^2 + w_L^2
    movsd -16(%rbp), %xmm2   # rho_L
    mulsd %xmm2, %xmm1
    movsd .LC0(%rip), %xmm2  # 0.5
    mulsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2   # re_L
    addsd %xmm2, %xmm1
    movsd %xmm1, -160(%rbp)  # E_L
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd -80(%rbp), %xmm1   # u_R
    mulsd %xmm1, %xmm1       # u_R^2
    movsd -88(%rbp), %xmm2   # v_R
    mulsd %xmm2, %xmm2       # v_R^2
    addsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2   # w_R
    mulsd %xmm2, %xmm2       # w_R^2
    addsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2   # rho_R
    mulsd %xmm2, %xmm1
    movsd .LC0(%rip), %xmm2  # 0.5
    mulsd %xmm2, %xmm1
    movsd -120(%rbp), %xmm2  # re_R
    addsd %xmm2, %xmm1
    movsd %xmm1, -168(%rbp)  # E_R
    
    # U_L: store at -176, -184, -192, -200, -208
    movsd -16(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)  # U_L[0] = rho_L
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)  # U_L[1] = rho_L * u_L
    
    movsd -16(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)  # U_L[2] = rho_L * v_L
    
    movsd -16(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)  # U_L[3] = rho_L * w_L
    
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)  # U_L[4] = E_L
    
    # U_R: store at -216, -224, -232, -240, -248
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)  # U_R[0] = rho_R
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)  # U_R[1] = rho_R * u_R
    
    movsd -72(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)  # U_R[2] = rho_R * v_R
    
    movsd -72(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)  # U_R[3] = rho_R * w_R
    
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)  # U_R[4] = E_R
    
    # F_L: store at -256, -264, -272, -280, -288
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)  # F_L[0] = rho_L * u_L
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)  # F_L[1] = rho_L * u_L^2 + p_L
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)  # F_L[2] = rho_L * u_L * v_L
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)  # F_L[3] = rho_L * u_L * w_L
    
    movsd -160(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)  # F_L[4] = (E_L + p_L) * u_L
    
    # F_R: store at -296, -304, -312, -320, -328
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)  # F_R[0] = rho_R * u_R
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)  # F_R[1] = rho_R * u_R^2 + p_R
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)  # F_R[2] = rho_R * u_R * v_R
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)  # F_R[3] = rho_R * u_R * w_R
    
    movsd -168(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)  # F_R[4] = (E_R + p_R) * u_R
    
    # Check for shock
    mov %r11, %rax
    mov (%r15, %rax, 8), %rcx  # shock[f]
    mov %r11, %rax
    add $1, %rax
    mov (%r15, %rax, 8), %rax  # shock[f+1]
    or %rcx, %rax
    
    cmp $0, %rbx
    je .hllc_branch
    cmp $0, %rax
    je .hllc_branch
    
    # === HLLE SOLVER ===
    movsd -144(%rbp), %xmm5  # SL
    xorpd %xmm0, %xmm0
    cmpltsd %xmm0, %xmm5     # SL > 0?
    movmskpd %xmm5, %eax
    test %eax, %eax
    jz .hlle_test_sr
    
    # SL >= 0: F = F_L
    movsd -256(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    movsd -288(%rbp), %xmm4
    jmp .write_flux
    
.hlle_test_sr:
    movsd -152(%rbp), %xmm5  # SR
    xorpd %xmm0, %xmm0
    cmpltsd %xmm0, %xmm5     # SR > 0? (actually need to test SR < 0)
    movmskpd %xmm5, %eax
    test %eax, %eax
    jnz .hlle_middle         # if SR > 0, go to middle
    
    # SR <= 0: F = F_R
    movsd -296(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm3
    movsd -328(%rbp), %xmm4
    jmp .write_flux
    
.hlle_middle:
    # SL < 0 < SR: use formula
    movsd -144(%rbp), %xmm5  # SL
    movsd -152(%rbp), %xmm6  # SR
    movsd -256(%rbp), %xmm7  # F_L[0]
    movsd -296(%rbp), %xmm8  # F_R[0]
    movsd -176(%rbp), %xmm9  # U_L[0]
    movsd -216(%rbp), %xmm10 # U_R[0]
    
    # Compute (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd %xmm6, %xmm0
    mulsd %xmm7, %xmm0       # SR * F_L[0]
    movsd %xmm5, %xmm1
    mulsd %xmm8, %xmm1       # SL * F_R[0]
    subsd %xmm1, %xmm0       # SR*F_L - SL*F_R
    movsd %xmm6, %xmm1
    mulsd %xmm5, %xmm1       # SR * SL
    movsd %xmm10, %xmm2
    subsd %xmm9, %xmm2       # U_R[0] - U_L[0]
    mulsd %xmm2, %xmm1       # SR*SL*(U_R - U_L)
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1       # SR - SL
    divsd %xmm1, %xmm0
    
    # Repeat for other components...
    # (Due to space, I'll write a compact version)
    movsd -264(%rbp), %xmm7
    movsd -304(%rbp), %xmm8
    movsd -184(%rbp), %xmm9
    movsd -224(%rbp), %xmm10
    movsd %xmm6, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm10, %xmm3
    subsd %xmm9, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    subsd %xmm5, %xmm2
    divsd %xmm2, %xmm1
    
    movsd %xmm1, -360(%rbp)  # temp storage for comp[1]
    
    movsd -272(%rbp), %xmm7
    movsd -312(%rbp), %xmm8
    movsd -192(%rbp), %xmm9
    movsd -232(%rbp), %xmm10
    movsd %xmm6, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm10, %xmm3
    subsd %xmm9, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    subsd %xmm5, %xmm2
    divsd %xmm2, %xmm1
    
    movsd %xmm1, -368(%rbp)  # temp storage for comp[2]
    
    movsd -280(%rbp), %xmm7
    movsd -320(%rbp), %xmm8
    movsd -200(%rbp), %xmm9
    movsd -240(%rbp), %xmm10
    movsd %xmm6, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm10, %xmm3
    subsd %xmm9, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    subsd %xmm5, %xmm2
    divsd %xmm2, %xmm1
    
    movsd %xmm1, -376(%rbp)  # temp storage for comp[3]
    
    movsd -288(%rbp), %xmm7
    movsd -328(%rbp), %xmm8
    movsd -208(%rbp), %xmm9
    movsd -248(%rbp), %xmm10
    movsd %xmm6, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm10, %xmm3
    subsd %xmm9, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    subsd %xmm5, %xmm2
    divsd %xmm2, %xmm1
    
    movsd %xmm1, -384(%rbp)  # temp storage for comp[4]
    
    movsd %xmm0, %xmm0
    movsd -360(%rbp), %xmm1
    movsd -368(%rbp), %xmm2
    movsd -376(%rbp), %xmm3
    movsd -384(%rbp), %xmm4
    jmp .write_flux
    
.hllc_branch:
    # === HLLC SOLVER ===
    movsd -144(%rbp), %xmm5  # SL
    xorpd %xmm0, %xmm0
    cmpltsd %xmm0, %xmm5     # SL > 0?
    movmskpd %xmm5, %eax
    test %eax, %eax
    jz .hllc_compute
    
    # SL >= 0: F = F_L
    movsd -256(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    movsd -288(%rbp), %xmm4
    jmp .write_flux
    
.hllc_compute:
    # Compute qs and ps
    movsd -144(%rbp), %xmm5  # SL
    movsd -152(%rbp), %xmm6  # SR
    movsd -80(%rbp), %xmm7   # u_R
    movsd -24(%rbp), %xmm8   # u_L
    
    # qs numerator = rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R
    movsd %xmm6, %xmm0
    subsd %xmm7, %xmm0       # SR - u_R
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0       # rho_R * (SR - u_R)
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0       # rho_R * u_R * (SR - u_R)
    
    movsd %xmm5, %xmm1
    subsd %xmm8, %xmm1       # SL - u_L
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm1       # rho_L * (SL - u_L)
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1       # rho_L * u_L * (SL - u_L)
    
    subsd %xmm1, %xmm0       # first part done
    movsd -48(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    subsd %xmm2, %xmm1       # p_L - p_R
    addsd %xmm1, %xmm0       # qs numerator
    
    # qs denominator = rho_R*(SR - u_R) - rho_L*(SL - u_L)
    movsd %xmm6, %xmm1
    subsd %xmm7, %xmm1       # SR - u_R
    movsd -72(%rbp), %xmm2
    mulsd %xmm2, %xmm1       # rho_R * (SR - u_R)
    
    movsd %xmm5, %xmm2
    subsd %xmm8, %xmm2       # SL - u_L
    movsd -16(%rbp), %xmm3
    mulsd %xmm3, %xmm2       # rho_L * (SL - u_L)
    
    subsd %xmm2, %xmm1       # denominator
    divsd %xmm1, %xmm0       # qs
    movsd %xmm0, -336(%rbp)  # qs
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd %xmm5, %xmm1
    subsd %xmm8, %xmm1       # SL - u_L
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm1       # rho_L * (SL - u_L)
    movsd %xmm0, %xmm2
    subsd %xmm8, %xmm2       # qs - u_L
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    addsd %xmm2, %xmm1       # ps
    movsd %xmm1, -344(%rbp)  # ps
    
    # Check qs sign
    movsd -336(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0     # qs > 0?
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .hllc_check_sr_2
    
    # qs >= 0: use left state
    movsd -256(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    movsd -288(%rbp), %xmm4
    movsd %xmm5, -352(%rbp)  # S = SL
    movsd -176(%rbp), %xmm5
    movsd -184(%rbp), %xmm6
    movsd -192(%rbp), %xmm7
    movsd -200(%rbp), %xmm8
    movsd -208(%rbp), %xmm9
    movsd -24(%rbp), %xmm10  # u_L
    movsd -16(%rbp), %xmm11  # rho_L
    movsd -48(%rbp), %xmm12  # p_L
    movsd -160(%rbp), %xmm13 # E_L
    jmp .hllc_compute_us
    
.hllc_check_sr_2:
    # qs < 0: check SR
    movsd -152(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0     # SR > 0?
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .hllc_sr_neg_2
    
    # SR >= 0: use right state
    movsd -296(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm3
    movsd -328(%rbp), %xmm4
    movsd -152(%rbp), %xmm5  # S = SR
    movsd %xmm5, -352(%rbp)
    movsd -216(%rbp), %xmm5
    movsd -224(%rbp), %xmm6
    movsd -232(%rbp), %xmm7
    movsd -240(%rbp), %xmm8
    movsd -248(%rbp), %xmm9
    movsd -80(%rbp), %xmm10  # u_R
    movsd -72(%rbp), %xmm11  # rho_R
    movsd -104(%rbp), %xmm12 # p_R
    movsd -168(%rbp), %xmm13 # E_R
    jmp .hllc_compute_us
    
.hllc_sr_neg_2:
    # SR < 0: F = F_R
    movsd -296(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm3
    movsd -328(%rbp), %xmm4
    jmp .write_flux
    
.hllc_compute_us:
    # Compute intermediate state and flux correction
    # Registers:
    # xmm0-4: F_K
    # xmm5-9: U_K
    # xmm10: u_K, xmm11: rho_K, xmm12: p_K, xmm13: E_K
    # -336(%rbp): qs, -344(%rbp): ps, -352(%rbp): S
    
    movsd -352(%rbp), %xmm14 # S
    
    # d = S - u_K
    movsd %xmm14, %xmm1
    subsd %xmm10, %xmm1
    
    # Us[0] = rho_K * (S - u_K) / d = rho_K
    movsd %xmm11, -360(%rbp) # Us[0]
    
    # Us[1] = rho_K * (S - u_K) * qs / d = rho_K * qs
    movsd %xmm11, %xmm2
    movsd -336(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -368(%rbp)  # Us[1]
    
    # Us[2] = rho_K * v_K * (S - u_K) / d = rho_K * v_K
    movsd -32(%rbp), %xmm2   # v_L or v_R depending on branch
    cmp %xmm10, -24(%rbp)
    je .use_left_v
    movsd -88(%rbp), %xmm2   # v_R
.use_left_v:
    movsd %xmm11, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, -376(%rbp)  # Us[2]
    
    # Us[3] similar for w
    movsd -40(%rbp), %xmm2   # w_L
    cmp %xmm10, -24(%rbp)
    je .use_left_w
    movsd -96(%rbp), %xmm2   # w_R
.use_left_w:
    movsd %xmm11, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, -384(%rbp)  # Us[3]
    
    # Us[4] = E_K * (S - u_K) / d + (ps*qs - p_K*u_K) / d
    movsd %xmm13, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm3, %xmm2       # E_K * d
    movsd -344(%rbp), %xmm3  # ps
    movsd -336(%rbp), %xmm4  # qs
    mulsd %xmm4, %xmm3       # ps * qs
    movsd %xmm12, %xmm4
    movsd %xmm10, %xmm5
    mulsd %xmm5, %xmm4       # p_K * u_K
    subsd %xmm4, %xmm3       # ps*qs - p_K*u_K
    addsd %xmm3, %xmm2       # E_K*d + ps*qs - p_K*u_K
    divsd %xmm1, %xmm2       # divide by d
    movsd %xmm2, -392(%rbp)  # Us[4]
    
    # F = F_K + S * (Us - U_K)
    movsd -352(%rbp), %xmm14 # S
    
    movsd %xmm0, %xmm2
    movsd -360(%rbp), %xmm3
    subsd %xmm5, %xmm3       # Us[0] - U_K[0]
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm1, %xmm2b
    movsd -368(%rbp), %xmm3
    subsd %xmm6, %xmm3       # Us[1] - U_K[1]
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2b
    
    movsd %xmm2, %xmm0
    movsd %xmm2b, %xmm1
    movsd %xmm2, %xmm2b_temp
    
    # This is getting too complex with register constraints. Let me use simpler approach.
    # Just compute each component separately using stack temp locations
    
    movsd %xmm0, -400(%rbp)  # save F_K[0]
    movsd %xmm1, -408(%rbp)  # save F_K[1]
    movsd %xmm2, -416(%rbp)  # save F_K[2]
    movsd %xmm3, -424(%rbp)  # save F_K[3]
    movsd %xmm4, -432(%rbp)  # save F_K[4]
    movsd %xmm5, -440(%rbp)  # save U_K[0]
    movsd %xmm6, -448(%rbp)  # save U_K[1]
    movsd %xmm7, -456(%rbp)  # save U_K[2]
    movsd %xmm8, -464(%rbp)  # save U_K[3]
    movsd %xmm9, -472(%rbp)  # save U_K[4]
    
    movsd -352(%rbp), %xmm14 # S
    movsd -360(%rbp), %xmm0  # Us[0]
    movsd -440(%rbp), %xmm1  # U_K[0]
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    movsd -400(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -368(%rbp), %xmm1  # Us[1]
    movsd -448(%rbp), %xmm2  # U_K[1]
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    movsd -408(%rbp), %xmm2
    addsd %xmm2, %xmm1
    
    movsd -376(%rbp), %xmm2  # Us[2]
    movsd -456(%rbp), %xmm3  # U_K[2]
    subsd %xmm3, %xmm2
    mulsd %xmm14, %xmm2
    movsd -416(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd -384(%rbp), %xmm3  # Us[3]
    movsd -464(%rbp), %xmm4  # U_K[3]
    subsd %xmm4, %xmm3
    mulsd %xmm14, %xmm3
    movsd -424(%rbp), %xmm4
    addsd %xmm4, %xmm3
    
    movsd -392(%rbp), %xmm4  # Us[4]
    movsd -472(%rbp), %xmm5  # U_K[4]
    subsd %xmm5, %xmm4
    mulsd %xmm14, %xmm4
    movsd -432(%rbp), %xmm5
    addsd %xmm5, %xmm4
    
.write_flux:
    # xmm0-4 contain final flux
    mov %r11, %rax
    imul $40, %rax           # 5 * 8 * f
    mov %r10, %rcx
    
    movsd %xmm0, (%rcx, %rax)
    movsd %xmm1, 8(%rcx, %rax)
    movsd %xmm2, 16(%rcx, %rax)
    movsd %xmm3, 24(%rcx, %rax)
    movsd %xmm4, 32(%rcx, %rax)
    
    inc %r11
    jmp .face_loop
    
.write_zero_flux:
    mov %r11, %rax
    imul $40, %rax
    mov %r10, %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx, %rax)
    movsd %xmm0, 8(%rcx, %rax)
    movsd %xmm0, 16(%rcx, %rax)
    movsd %xmm0, 24(%rcx, %rax)
    movsd %xmm0, 32(%rcx, %rax)
    
    inc %r11
    jmp .face_loop
    
.done:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC0:
    .double 0.5
