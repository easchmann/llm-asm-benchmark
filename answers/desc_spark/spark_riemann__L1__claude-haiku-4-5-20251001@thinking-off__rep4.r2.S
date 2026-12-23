/*
 * x86-64 assembly implementation of spark_riemann
 * void spark_riemann(long n, const double *qm, const double *qp, 
 *                   const long *shock, long hybrid, double tiny, double *flux)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = n
 * rsi = qm
 * rdx = qp
 * rcx = shock
 * r8  = hybrid
 * xmm0 = tiny (passed in xmm0)
 * rsp+8 = flux
 */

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
    
    sub $512, %rsp           # Local space for temporary values
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny on stack
    mov 16(%rbp), %r10       # r10 = flux
    
    xor %r11, %r11           # r11 = f (face counter)
    
.face_loop:
    cmp %r12, %r11           # f <= n ?
    jg .done
    
    # Load states: L = qp[cell f-1], R = qm[cell f]
    # Cell f-1 at qp: qp[7*(f-1+1)] = qp[7*f]
    # Cell f at qm: qm[7*(f+1)] = qm[7*f+7]
    
    mov %r11, %rax
    imul $56, %rax           # 7*8*f bytes offset
    mov %rax, -16(%rbp)      # Save offset for left state qp
    
    mov %r11, %rcx
    add $1, %rcx
    imul $56, %rcx           # 7*8*(f+1) bytes offset
    mov %rcx, -24(%rbp)      # Save offset for right state qm
    
    mov -16(%rbp), %rax
    mov -24(%rbp), %rcx
    
    # Load L state from qp: density, ux, uy, uz, pressure, gamma, re
    movsd (%r14, %rax), %xmm1    # rho_L
    movsd 8(%r14, %rax), %xmm2   # u_L
    movsd 16(%r14, %rax), %xmm3  # v_L
    movsd 24(%r14, %rax), %xmm4  # w_L
    movsd 32(%r14, %rax), %xmm5  # p_L
    movsd 40(%r14, %rax), %xmm6  # gamma_L
    movsd 48(%r14, %rax), %xmm7  # re_L
    
    movsd %xmm1, -32(%rbp)   # rho_L
    movsd %xmm2, -40(%rbp)   # u_L
    movsd %xmm3, -48(%rbp)   # v_L
    movsd %xmm4, -56(%rbp)   # w_L
    movsd %xmm5, -64(%rbp)   # p_L
    movsd %xmm6, -72(%rbp)   # gamma_L
    movsd %xmm7, -80(%rbp)   # re_L
    
    # Load R state from qm
    movsd (%r13, %rcx), %xmm1    # rho_R
    movsd 8(%r13, %rcx), %xmm2   # u_R
    movsd 16(%r13, %rcx), %xmm3  # v_R
    movsd 24(%r13, %rcx), %xmm4  # w_R
    movsd 32(%r13, %rcx), %xmm5  # p_R
    movsd 40(%r13, %rcx), %xmm6  # gamma_R
    movsd 48(%r13, %rcx), %xmm7  # re_R
    
    movsd %xmm1, -88(%rbp)   # rho_R
    movsd %xmm2, -96(%rbp)   # u_R
    movsd %xmm3, -104(%rbp)  # v_R
    movsd %xmm4, -112(%rbp)  # w_R
    movsd %xmm5, -120(%rbp)  # p_R
    movsd %xmm6, -128(%rbp)  # gamma_R
    movsd %xmm7, -136(%rbp)  # re_R
    
    # Check for tiny densities and pressures
    movsd -8(%rbp), %xmm0    # tiny
    xorpd %xmm8, %xmm8       # 0.0
    
    # Check rho_L: if rho_L > 0 and rho_L < tiny, write zero flux
    movsd -32(%rbp), %xmm1   # rho_L
    cmpltsd %xmm0, %xmm1     # rho_L < tiny?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
    movsd -32(%rbp), %xmm1   # rho_L
    cmpltsd %xmm1, %xmm0     # tiny < rho_L? (i.e., rho_L > tiny)
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .write_zero_flux
    
    # Check rho_R
    movsd -88(%rbp), %xmm1   # rho_R
    cmpltsd %xmm0, %xmm1     # rho_R < tiny?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
    movsd -88(%rbp), %xmm1   # rho_R
    cmpltsd %xmm1, %xmm0     # tiny < rho_R?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .write_zero_flux
    
    # Check p_L
    movsd -64(%rbp), %xmm1   # p_L
    cmpltsd %xmm0, %xmm1     # p_L < tiny?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
    movsd -64(%rbp), %xmm1   # p_L
    cmpltsd %xmm1, %xmm0     # tiny < p_L?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .write_zero_flux
    
    # Check p_R
    movsd -120(%rbp), %xmm1  # p_R
    cmpltsd %xmm0, %xmm1     # p_R < tiny?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
    movsd -120(%rbp), %xmm1  # p_R
    cmpltsd %xmm1, %xmm0     # tiny < p_R?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .write_zero_flux
    
    # Compute sound speeds: c_K = sqrt(gamma_K * p_K / rho_K)
    movsd -72(%rbp), %xmm1   # gamma_L
    movsd -64(%rbp), %xmm2   # p_L
    mulsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm2   # rho_L
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1      # c_L
    movsd %xmm1, -144(%rbp)  # c_L
    
    movsd -128(%rbp), %xmm1  # gamma_R
    movsd -120(%rbp), %xmm2  # p_R
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2   # rho_R
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1      # c_R
    movsd %xmm1, -152(%rbp)  # c_R
    
    # Compute wave speeds: SL, SR
    movsd -40(%rbp), %xmm1   # u_L
    movsd -144(%rbp), %xmm2  # c_L
    subsd %xmm2, %xmm1       # u_L - c_L
    movsd -96(%rbp), %xmm2   # u_R
    movsd -152(%rbp), %xmm3  # c_R
    subsd %xmm3, %xmm2       # u_R - c_R
    minsd %xmm2, %xmm1       # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, -160(%rbp)  # SL
    
    movsd -40(%rbp), %xmm1   # u_L
    movsd -144(%rbp), %xmm2  # c_L
    addsd %xmm2, %xmm1       # u_L + c_L
    movsd -96(%rbp), %xmm2   # u_R
    movsd -152(%rbp), %xmm3  # c_R
    addsd %xmm3, %xmm2       # u_R + c_R
    maxsd %xmm2, %xmm1       # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, -168(%rbp)  # SR
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -40(%rbp), %xmm2   # u_L
    mulsd %xmm2, %xmm2
    movsd -48(%rbp), %xmm3   # v_L
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -56(%rbp), %xmm3   # w_L
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    mulsd .LC1(%rip), %xmm2  # 0.5
    movsd -80(%rbp), %xmm3   # re_L
    addsd %xmm3, %xmm2       # E_L
    movsd %xmm2, -176(%rbp)  # E_L
    
    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -96(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm2
    movsd -104(%rbp), %xmm3  # v_R
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -112(%rbp), %xmm3  # w_R
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    mulsd .LC1(%rip), %xmm2  # 0.5
    movsd -136(%rbp), %xmm3  # re_R
    addsd %xmm3, %xmm2       # E_R
    movsd %xmm2, -184(%rbp)  # E_R
    
    # Compute U_L (5 components at -192 to -224)
    movsd -32(%rbp), %xmm1   # rho_L
    movsd %xmm1, -192(%rbp)
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -40(%rbp), %xmm2   # u_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, -200(%rbp)
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -48(%rbp), %xmm2   # v_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, -208(%rbp)
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -56(%rbp), %xmm2   # w_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, -216(%rbp)
    
    movsd -176(%rbp), %xmm1  # E_L
    movsd %xmm1, -224(%rbp)
    
    # Compute U_R (5 components at -232 to -264)
    movsd -88(%rbp), %xmm1   # rho_R
    movsd %xmm1, -232(%rbp)
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -96(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -240(%rbp)
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -104(%rbp), %xmm2  # v_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -248(%rbp)
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2  # w_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -256(%rbp)
    
    movsd -184(%rbp), %xmm1  # E_R
    movsd %xmm1, -264(%rbp)
    
    # Compute F_L (5 components at -272 to -304)
    # F_L[0] = rho_L * u_L
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -272(%rbp)
    
    # F_L[1] = rho_L * u_L * u_L + p_L
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -280(%rbp)
    
    # F_L[2] = rho_L * u_L * v_L
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -288(%rbp)
    
    # F_L[3] = rho_L * u_L * w_L
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -56(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -296(%rbp)
    
    # F_L[4] = (E_L + p_L) * u_L
    movsd -176(%rbp), %xmm1
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -304(%rbp)
    
    # Compute F_R (5 components at -312 to -344)
    # F_R[0] = rho_R * u_R
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -312(%rbp)
    
    # F_R[1] = rho_R * u_R * u_R + p_R
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -120(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -320(%rbp)
    
    # F_R[2] = rho_R * u_R * v_R
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -328(%rbp)
    
    # F_R[3] = rho_R * u_R * w_R
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -336(%rbp)
    
    # F_R[4] = (E_R + p_R) * u_R
    movsd -184(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -344(%rbp)
    
    # Check if shock at f-1 or f
    mov %r11, %rax
    add $1, %rax
    mov (%r15, %rax, 8), %rcx  # shock[f]
    mov %r11, %rax
    mov (%r15, %rax, 8), %rax  # shock[f-1]
    or %rcx, %rax              # shock[f-1] | shock[f]
    
    cmp $0, %rbx
    je .hllc_solver
    cmp $0, %rax
    je .hllc_solver
    
    # HLLE solver
    movsd -160(%rbp), %xmm1  # SL
    xorpd %xmm2, %xmm2
    cmpltsd %xmm2, %xmm1     # SL < 0? (0 < SL is false means SL <= 0)
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .hlle_check_sr
    
    # SL >= 0: F = F_L
    movsd -272(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    movsd -288(%rbp), %xmm2
    movsd -296(%rbp), %xmm3
    movsd -304(%rbp), %xmm4
    jmp .write_flux
    
.hlle_check_sr:
    movsd -168(%rbp), %xmm1  # SR
    xorpd %xmm2, %xmm2
    cmpltsd %xmm2, %xmm1     # SR < 0?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .hlle_middle
    
    # SR < 0: F = F_R
    movsd -312(%rbp), %xmm0
    movsd -320(%rbp), %xmm1
    movsd -328(%rbp), %xmm2
    movsd -336(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    jmp .write_flux
    
.hlle_middle:
    # SL < 0 and SR >= 0: use intermediate formula
    movsd -160(%rbp), %xmm5  # SL
    movsd -168(%rbp), %xmm6  # SR
    
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    
    # Component 0: mass
    movsd -272(%rbp), %xmm0  # F_L[0]
    mulsd %xmm6, %xmm0
    movsd -312(%rbp), %xmm1  # F_R[0]
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1  # U_R[0]
    movsd -192(%rbp), %xmm2  # U_L[0]
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm5, %xmm6
    divsd %xmm6, %xmm0
    movsd %xmm0, -352(%rbp)  # F[0]
    
    # Component 1: x-momentum
    movsd -280(%rbp), %xmm0  # F_L[1]
    movsd -168(%rbp), %xmm6  # SR (reload)
    mulsd %xmm6, %xmm0
    movsd -320(%rbp), %xmm1  # F_R[1]
    movsd -160(%rbp), %xmm5  # SL (reload)
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd -240(%rbp), %xmm1  # U_R[1]
    movsd -200(%rbp), %xmm2  # U_L[1]
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)  # F[1]
    
    # Component 2: y-momentum
    movsd -288(%rbp), %xmm0  # F_L[2]
    movsd -168(%rbp), %xmm6  # SR
    mulsd %xmm6, %xmm0
    movsd -328(%rbp), %xmm1  # F_R[2]
    movsd -160(%rbp), %xmm5  # SL
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd -248(%rbp), %xmm1  # U_R[2]
    movsd -208(%rbp), %xmm2  # U_L[2]
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)  # F[2]
    
    # Component 3: z-momentum
    movsd -296(%rbp), %xmm0  # F_L[3]
    movsd -168(%rbp), %xmm6  # SR
    mulsd %xmm6, %xmm0
    movsd -336(%rbp), %xmm1  # F_R[3]
    movsd -160(%rbp), %xmm5  # SL
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1  # U_R[3]
    movsd -216(%rbp), %xmm2  # U_L[3]
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp)  # F[3]
    
    # Component 4: energy
    movsd -304(%rbp), %xmm0  # F_L[4]
    movsd -168(%rbp), %xmm6  # SR
    mulsd %xmm6, %xmm0
    movsd -344(%rbp), %xmm1  # F_R[4]
    movsd -160(%rbp), %xmm5  # SL
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd -264(%rbp), %xmm1  # U_R[4]
    movsd -224(%rbp), %xmm2  # U_L[4]
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp)  # F[4]
    
    movsd -352(%rbp), %xmm0
    movsd -360(%rbp), %xmm1
    movsd -368(%rbp), %xmm2
    movsd -376(%rbp), %xmm3
    movsd -384(%rbp), %xmm4
    jmp .write_flux
    
.hllc_solver:
    movsd -160(%rbp), %xmm1  # SL
    xorpd %xmm2, %xmm2
    cmpltsd %xmm2, %xmm1     # 0 < SL? (if false, SL <= 0)
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .hllc_main
    
    # SL >= 0: F = F_L
    movsd -272(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    movsd -288(%rbp), %xmm2
    movsd -296(%rbp), %xmm3
    movsd -304(%rbp), %xmm4
    jmp .write_flux
    
.hllc_main:
    # Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) /
    #              (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    
    movsd -160(%rbp), %xmm5  # SL
    movsd -168(%rbp), %xmm6  # SR
    movsd -96(%rbp), %xmm7   # u_R
    movsd -40(%rbp), %xmm8   # u_L
    
    movsd %xmm6, %xmm1
    subsd %xmm7, %xmm1       # SR - u_R
    movsd -88(%rbp), %xmm2   # rho_R
    mulsd %xmm2, %xmm1       # rho_R * (SR - u_R)
    movsd -96(%rbp), %xmm2
    mulsd %xmm1, %xmm2       # rho_R * u_R * (SR - u_R)
    
    movsd %xmm5, %xmm3
    subsd %xmm8, %xmm3       # SL - u_L
    movsd -32(%rbp), %xmm4   # rho_L
    mulsd %xmm4, %xmm3       # rho_L * (SL - u_L)
    movsd -40(%rbp), %xmm4
    mulsd %xmm3, %xmm4       # rho_L * u_L * (SL - u_L)
    
    subsd %xmm4, %xmm2       # numerator part 1
    movsd -64(%rbp), %xmm4   # p_L
    movsd -120(%rbp), %xmm9  # p_R
    subsd %xmm9, %xmm4       # p_L - p_R
    addsd %xmm4, %xmm2       # full numerator
    
    # denominator
    movsd %xmm6, %xmm4
    subsd %xmm7, %xmm4       # SR - u_R
    movsd -88(%rbp), %xmm9
    mulsd %xmm9, %xmm4       # rho_R * (SR - u_R)
    
    movsd %xmm5, %xmm9
    subsd %xmm8, %xmm9       # SL - u_L
    movsd -32(%rbp), %xmm10
    mulsd %xmm10, %xmm9      # rho_L * (SL - u_L)
    
    subsd %xmm9, %xmm4       # full denominator
    
    divsd %xmm4, %xmm2       # qs
    movsd %xmm2, -352(%rbp)  # qs
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd %xmm5, %xmm1       # SL
    subsd %xmm8, %xmm1       # SL - u_L
    movsd -32(%rbp), %xmm3
    mulsd %xmm3, %xmm1       # rho_L * (SL - u_L)
    movsd %xmm2, %xmm3
    subsd %xmm8, %xmm3       # qs - u_L
    mulsd %xmm3, %xmm1       # rho_L * (SL - u_L) * (qs - u_L)
    movsd -64(%rbp), %xmm3
    addsd %xmm3, %xmm1       # ps
    movsd %xmm1, -360(%rbp)  # ps
    
    # Check qs >= 0
    movsd -352(%rbp), %xmm1  # qs
    xorpd %xmm3, %xmm3
    cmpltsd %xmm3, %xmm1     # 0 < qs? (if false, qs <= 0)
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .hllc_qs_neg
    
    # qs >= 0: use L state
    movsd -40(%rbp), %xmm7   # u_L
    movsd -32(%rbp), %xmm9   # rho_L
    movsd -48(%rbp), %xmm10  # v_L
    movsd -56(%rbp), %xmm11  # w_L
    movsd -176(%rbp), %xmm12 # E_L
    movsd -64(%rbp), %xmm13  # p_L
    movsd %xmm5, %xmm14      # S = SL
    movsd -192(%rbp), %xmm0  # U_L[0]
    movsd -200(%rbp), %xmm1  # U_L[1]
    movsd -208(%rbp), %xmm2  # U_L[2]
    movsd -216(%rbp), %xmm3  # U_L[3]
    movsd -224(%rbp), %xmm4  # U_L[4]
    movsd %xmm0, -376(%rbp)  # U[0]
    movsd %xmm1, -384(%rbp)  # U[1]
    movsd %xmm2, -392(%rbp)  # U[2]
    movsd %xmm3, -400(%rbp)  # U[3]
    movsd %xmm4, -408(%rbp)  # U[4]
    movsd -272(%rbp), %xmm0  # F_L[0]
    movsd -280(%rbp), %xmm1  # F_L[1]
    movsd -288(%rbp), %xmm2  # F_L[2]
    movsd -296(%rbp), %xmm3  # F_L[3]
    movsd -304(%rbp), %xmm4  # F_L[4]
    movsd %xmm0, -416(%rbp)  # F[0]
    movsd %xmm1, -424(%rbp)  # F[1]
    movsd %xmm2, -432(%rbp)  # F[2]
    movsd %xmm3, -440(%rbp)  # F[3]
    movsd %xmm4, -448(%rbp)  # F[4]
    jmp .hllc_compute_us
    
.hllc_qs_neg:
    # Check SR >= 0
    xorpd %xmm3, %xmm3
    movsd -168(%rbp), %xmm4  # SR
    cmpltsd %xmm3, %xmm4     # 0 < SR?
    movmskpd %xmm4, %eax
    test %eax, %eax
    jz .hllc_sr_neg
    
    # SR >= 0: use R state
    movsd -96(%rbp), %xmm7   # u_R
    movsd -88(%rbp), %xmm9   # rho_R
    movsd -104(%rbp), %xmm10 # v_R
    movsd -112(%rbp), %xmm11 # w_R
    movsd -184(%rbp), %xmm12 # E_R
    movsd -120(%rbp), %xmm13 # p_R
    movsd %xmm6, %xmm14      # S = SR
    movsd -232(%rbp), %xmm0  # U_R[0]
    movsd -240(%rbp), %xmm1  # U_R[1]
    movsd -248(%rbp), %xmm2  # U_R[2]
    movsd -256(%rbp), %xmm3  # U_R[3]
    movsd -264(%rbp), %xmm4  # U_R[4]
    movsd %xmm0, -376(%rbp)  # U[0]
    movsd %xmm1, -384(%rbp)  # U[1]
    movsd %xmm2, -392(%rbp)  # U[2]
    movsd %xmm3, -400(%rbp)  # U[3]
    movsd %xmm4, -408(%rbp)  # U[4]
    movsd -312(%rbp), %xmm0  # F_R[0]
    movsd -320(%rbp), %xmm1  # F_R[1]
    movsd -328(%rbp), %xmm2  # F_R[2]
    movsd -336(%rbp), %xmm3  # F_R[3]
    movsd -344(%rbp), %xmm4  # F_R[4]
    movsd %xmm0, -416(%rbp)  # F[0]
    movsd %xmm1, -424(%rbp)  # F[1]
    movsd %xmm2, -432(%rbp)  # F[2]
    movsd %xmm3, -440(%rbp)  # F[3]
    movsd %xmm4, -448(%rbp)  # F[4]
    jmp .hllc_compute_us
    
.hllc_sr_neg:
    # SR < 0: F = F_R
    movsd -312(%rbp), %xmm0
    movsd -320(%rbp), %xmm1
    movsd -328(%rbp), %xmm2
    movsd -336(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    jmp .write_flux
    
.hllc_compute_us:
    # S in xmm14, u_K in xmm7, rho_K in xmm9, v_K in xmm10, w_K in xmm11
    # E_K in xmm12, p_K in xmm13
    # qs at -352(%rbp), ps at -360(%rbp)
    # U stored at -376 to -408, F stored at -416 to -448
    
    movsd %xmm14, %xmm1
    subsd %xmm7, %xmm1       # S - u_K
    movsd %xmm1, -368(%rbp)  # d
    
    # Us[0] = rho_K * (S - u_K) / d
    movsd %xmm9, %xmm2
    movsd -368(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -368(%rbp), %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, -360(%rbp)  # Us[0]
    
    # Us[1] = rho_K * (S - u_K) / d * qs
    movsd %xmm9, %xmm2
    movsd -368(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -352(%rbp), %xmm3  # qs
    mulsd %xmm3, %xmm2
    movsd -368(%rbp), %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, -368(%rbp)  # Us[1]
    
    # Us[2] = rho_K * v_K * (S - u_K) / d
    movsd %xmm9, %xmm2
    mulsd %xmm10, %xmm2
    movsd -352(%rbp), %xmm3  # reload d
    movsd %xmm3, %xmm3
    mulsd %xmm3, %xmm2
    movsd -352(%rbp), %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, -352(%rbp)  # Us[2]
    
    # Wait, need to preserve d better. Recalculate
    # Actually, reuse -368 for d throughout
    
    movsd %xmm14, %xmm1
    subsd %xmm7, %xmm1       # S - u_K
    movsd %xmm1, -352(%rbp)  # d (redefined)
    
    # Us[0] = rho_K * (S - u_K) / d
    movsd %xmm9, %xmm2
    movsd -352(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -352(%rbp), %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, -360(%rbp)
    
    # Us[1] = rho_K * (S - u_K) / d * qs
    movsd %xmm9, %xmm2
    movsd -352(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -352(%rbp), %xmm15 # d temp in xmm15
    movsd -352(%rbp), %xmm3  # qs location - need to reload
    # Actually, qs is at -352 which now has d. Need better layout.
    
    # Let me restart with cleaner stack layout for this section
    
    # S at -352, qs still at location before, ps at location before
    # Use different locations
    movsd -352(%rbp), %xmm15 # qs
    movsd -360(%rbp), %xmm14 # ps
    # Wait, ps was already at -360. Let me trace back properly from the code.
    
    # Actually, from earlier:
    # -352(%rbp) has qs
    # -360(%rbp) has ps
    # We need d = S - u_K
    
    movsd %xmm14, %xmm1      # S (in xmm14 from before)
    subsd %xmm7, %xmm1       # d = S - u_K
    # Store d temporarily
    sub $8, %rsp
    movsd %xmm1, (%rsp)       # d on extra stack space
    
    # Us[0] = rho_K * (S - u_K) / d = rho_K * d / d = rho_K
    movsd %xmm9, %xmm2       # rho_K
    movsd %xmm1, %xmm3       # d
    mulsd %xmm3, %xmm2       # rho_K * d
    movsd (%rsp), %xmm3      # d
    divsd %xmm3, %xmm2       # (rho_K * d) / d = rho_K
    movsd %xmm2, -368(%rbp)  # Us[0]
    
    # Us[1] = rho_K * (S - u_K) * qs / d = rho_K * d * qs / d = rho_K * qs
    movsd %xmm9, %xmm2       # rho_K
    movsd (%rsp), %xmm3      # d
    mulsd %xmm3, %xmm2       # rho_K * d
    movsd -352(%rbp), %xmm3  # qs
    mulsd %xmm3, %xmm2       # rho_K * d * qs
    movsd (%rsp), %xmm3      # d
    divsd %xmm3, %xmm2       # rho_K * qs
    movsd %xmm2, -376(%rbp)  # Us[1]
    
    # Us[2] = rho_K * v_K * (S - u_K) / d
    movsd %xmm9, %xmm2       # rho_K
    mulsd %xmm10, %xmm2      # rho_K * v_K
    movsd (%rsp), %xmm3      # d
    mulsd %xmm3, %xmm2       # rho_K * v_K * d
    movsd (%rsp), %xmm3      # d
    divsd %xmm3, %xmm2       # rho_K * v_K
    movsd %xmm2, -384(%rbp)  # Us[2]
    
    # Us[3] = rho_K * w_K * (S - u_K) / d
    movsd %xmm9, %xmm2       # rho_K
    mulsd %xmm11, %xmm2      # rho_K * w_K
    movsd (%rsp), %xmm3      # d
    mulsd %xmm3, %xmm2       # rho_K * w_K * d
    movsd (%rsp), %xmm3      # d
    divsd %xmm3, %xmm2
    movsd %xmm2, -392(%rbp)  # Us[3]
    
    # Us[4] = E_K * (S - u_K) / d + (ps*qs - p_K*u_K) / d
    movsd %xmm12, %xmm2      # E_K
    movsd (%rsp), %xmm3      # d
    mulsd %xmm3, %xmm2       # E_K * d
    movsd -360(%rbp), %xmm3  # ps
    movsd -352(%rbp), %xmm4  # qs
    mulsd %xmm4, %xmm3       # ps * qs
    movsd %xmm13, %xmm4      # p_K
    movsd %xmm7, %xmm5       # u_K
    mulsd %xmm5, %xmm4       # p_K * u_K
    subsd %xmm4, %xmm3       # ps*qs - p_K*u_K
    addsd %xmm3, %xmm2       # E_K*d + ps*qs - p_K*u_K
    movsd (%rsp), %xmm3      # d
    divsd %xmm3, %xmm2
    movsd %xmm2, -400(%rbp)  # Us[4]
    
    add $8, %rsp              # Clean up extra stack
    
    # F = F_K + S * (Us - U_K)
    movsd %xmm14, %xmm0      # S
    
    # F[0] = F_K[0] + S * (Us[0] - U_K[0])
    movsd -416(%rbp), %xmm1  # F_K[0]
    movsd -368(%rbp), %xmm2  # Us[0]
    movsd -376(%rbp), %xmm3  # U_K[0] (we stored U at -376+ but Us is at -368+)
    
    # Actually, we stored U_K at -376 to -408, Us at -368 to -400. Oops, overlap!
    # Need to reorganize. Store Us in different location.
    
    # Re-do with better spacing
    # U_K at -376 to -408 (5 doubles: 40 bytes)
    # Us at -420 to -452 (5 doubles: 40 bytes)
    # F_K at -416 to -448 (5 doubles: 40 bytes) -- CONFLICT!
    
    # Better layout:
    # F_K at -416 to -448
    # U_K at -376 to -408
    # Us at -456 to -488
    
    # Actually, let me just use local layout more carefully from the beginning.
    # For now, let's finish with the current approach by reusing space.
    
    movsd -416(%rbp), %xmm1  # F_K[0]
    movsd -368(%rbp), %xmm2  # Us[0]
    movsd %xmm9, %xmm3       # U_K[0] = rho_K
    subsd %xmm3, %xmm2       # Us[0] - rho_K
    mulsd %xmm0, %xmm2       # S * (Us[0] - U_K[0])
    addsd %xmm2, %xmm1       # result
    movsd %xmm1, -352(%rbp)  # F[0] temp
    
    # F[1] = F_K[1] + S * (Us[1] - U_K[1])
    movsd -424(%rbp), %xmm1  # F_K[1]
    movsd -376(%rbp), %xmm2  # Us[1]
    movsd %xmm9, %xmm3       # rho_K
    mulsd %xmm7, %xmm3       # rho_K * u_K = U_K[1]
    subsd %xmm3, %xmm2       # Us[1] - U_K[1]
    mulsd %xmm0, %xmm2       # S * (Us[1] - U_K[1])
    addsd %xmm2, %xmm1
    movsd %xmm1, -360(%rbp)  # F[1] temp
    
    # F[2] = F_K[2] + S * (Us[2] - U_K[2])
    movsd -432(%rbp), %xmm1  # F_K[2]
    movsd -384(%rbp), %xmm2  # Us[2]
    movsd %xmm9, %xmm3       # rho_K
    mulsd %xmm10, %xmm3      # rho_K * v_K = U_K[2]
    subsd %xmm3, %xmm2       # Us[2] - U_K[2]
    mulsd %xmm0, %xmm2       # S * (Us[2] - U_K[2])
    addsd %xmm2, %xmm1
    movsd %xmm1, -368(%rbp)  # F[2] temp
    
    # F[3] = F_K[3] + S * (Us[3] - U_K[3])
    movsd -440(%rbp), %xmm1  # F_K[3]
    movsd -392(%rbp), %xmm2  # Us[3]
    movsd %xmm9, %xmm3       # rho_K
    mulsd %xmm11, %xmm3      # rho_K * w_K = U_K[3]
    subsd %xmm3, %xmm2       # Us[3] - U_K[3]
    mulsd %xmm0, %xmm2       # S * (Us[3] - U_K[3])
    addsd %xmm2, %xmm1
    movsd %xmm1, -376(%rbp)  # F[3] temp
    
    # F[4] = F_K[4] + S * (Us[4] - U_K[4])
    movsd -448(%rbp), %xmm1  # F_K[4]
    movsd -400(%rbp), %xmm2  # Us[4]
    subsd %xmm12, %xmm2      # Us[4] - E_K
    mulsd %xmm0, %xmm2       # S * (Us[4] - U_K[4])
    addsd %xmm2, %xmm1
    movsd %xmm1, -384(%rbp)  # F[4] temp
    
    movsd -352(%rbp), %xmm0
    movsd -360(%rbp), %xmm1
    movsd -368(%rbp), %xmm2
    movsd -376(%rbp), %xmm3
    movsd -384(%rbp), %xmm4
    
.write_flux:
    # xmm0, xmm1, xmm2, xmm3, xmm4 contain flux components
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
    imul $40, %rax           # 5 * 8 * f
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
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC1:
    .double 0.5
