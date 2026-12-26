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
 * r9  = tiny (in xmm0 after entry)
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
    
    sub $256, %rsp           # Local space for temporary values
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny on stack
    mov 16(%rbp), %r10       # r10 = flux
    
    xor %r11, %r11           # r11 = f (face counter)
    
.face_loop:
    cmp %r11, %r12           # f <= n ?
    jl .done
    
    # Load states: L = qp[cell f-1], R = qm[cell f]
    # Cell index for face f: cell f-1 has index f-1, cell f has index f
    # Array indexing: state[i] at qp[7*(i+1)] or qm[7*(i+1)]
    
    lea -1(%r11), %rax       # f - 1
    lea 1(%rax), %rax        # (f-1) + 1 = f for qp indexing
    
    imul $56, %rax           # 7*8*(f) bytes offset
    mov %rax, -16(%rbp)      # Save offset for left state
    
    lea 1(%r11), %rax        # f + 1
    imul $56, %rax           # 7*8*(f+1) bytes offset
    mov %rax, -24(%rbp)      # Save offset for right state
    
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
    
    movsd -32(%rbp), %xmm1   # rho_L
    cmpnlesd %xmm0, %xmm1
    cmpltsd %xmm8, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
    movsd -88(%rbp), %xmm1   # rho_R
    cmpnlesd %xmm0, %xmm1
    cmpltsd %xmm8, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
    movsd -64(%rbp), %xmm1   # p_L
    cmpnlesd %xmm0, %xmm1
    cmpltsd %xmm8, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
    movsd -120(%rbp), %xmm1  # p_R
    cmpnlesd %xmm0, %xmm1
    cmpltsd %xmm8, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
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
    
    # Compute U_L and F_L
    movsd -32(%rbp), %xmm1   # rho_L
    movsd %xmm1, -192(%rbp)  # U_L[0]
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -40(%rbp), %xmm2   # u_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, -200(%rbp)  # U_L[1]
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -48(%rbp), %xmm2   # v_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, -208(%rbp)  # U_L[2]
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -56(%rbp), %xmm2   # w_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, -216(%rbp)  # U_L[3]
    
    movsd -176(%rbp), %xmm1  # E_L
    movsd %xmm1, -224(%rbp)  # U_L[4]
    
    # F_L[0] = rho_L * u_L
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -232(%rbp)
    
    # F_L[1] = rho_L * u_L * u_L + p_L
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -240(%rbp)
    
    # F_L[2] = rho_L * u_L * v_L
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -248(%rbp)
    
    # F_L[3] = rho_L * u_L * w_L
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -56(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -256(%rbp)
    
    # Compute U_R and F_R
    movsd -88(%rbp), %xmm1   # rho_R
    movsd %xmm1, -192+32(%rbp)  # U_R[0]
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -96(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -200+32(%rbp)  # U_R[1]
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -104(%rbp), %xmm2  # v_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -208+32(%rbp)  # U_R[2]
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2  # w_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -216+32(%rbp)  # U_R[3]
    
    movsd -184(%rbp), %xmm1  # E_R
    movsd %xmm1, -224+32(%rbp)  # U_R[4]
    
    # F_R[0] = rho_R * u_R
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -232+32(%rbp)
    
    # F_R[1] = rho_R * u_R * u_R + p_R
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -120(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -240+32(%rbp)
    
    # F_R[2] = rho_R * u_R * v_R
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -248+32(%rbp)
    
    # F_R[3] = rho_R * u_R * w_R
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -256+32(%rbp)
    
    # F_L[4] = (E_L + p_L) * u_L
    movsd -176(%rbp), %xmm1
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -224+32(%rbp)  # temp storage for F_L[4]
    
    # F_R[4] = (E_R + p_R) * u_R
    movsd -184(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -256+40(%rbp)  # temp for F_R[4]
    
    # Check if shock at f-1 or f
    lea 1(%r11), %rax        # f for shock[f]
    movq (%r15, %rax, 8), %rcx  # shock[f]
    lea (%r11), %rax        # f-1 for shock[f-1]
    movq (%r15, %rax, 8), %rax  # shock[f-1]
    or %rcx, %rax           # shock[f-1] | shock[f]
    
    cmp $0, %rbx
    je .hllc_solver
    cmp $0, %rax
    je .hllc_solver
    
    # HLLE solver
    movsd -160(%rbp), %xmm1  # SL
    xorpd %xmm2, %xmm2
    cmpltsd %xmm2, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .hlle_sl_check_sr
    
    # SL >= 0: F = F_L
    movsd -232(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    movsd -256(%rbp), %xmm3
    movsd -224+32(%rbp), %xmm4
    jmp .write_flux
    
.hlle_sl_check_sr:
    movsd -168(%rbp), %xmm1  # SR
    xorpd %xmm2, %xmm2
    cmpltsd %xmm1, %xmm2     # 0 < SR?
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .hlle_middle
    
    # SR <= 0: F = F_R
    movsd -232+32(%rbp), %xmm0
    movsd -240+32(%rbp), %xmm1
    movsd -248+32(%rbp), %xmm2
    movsd -256+32(%rbp), %xmm3
    movsd -256+40(%rbp), %xmm4
    jmp .write_flux
    
.hlle_middle:
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd -160(%rbp), %xmm5  # SL
    movsd -168(%rbp), %xmm6  # SR
    
    # Component 0: mass
    movsd -232(%rbp), %xmm0  # F_L[0]
    mulsd %xmm6, %xmm0
    movsd -232+32(%rbp), %xmm1  # F_R[0]
    movsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd -192+32(%rbp), %xmm1  # U_R[0]
    movsd -192(%rbp), %xmm2  # U_L[0]
    subsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1
    divsd %xmm1, %xmm0
    
    # Component 1: x-momentum
    movsd -240(%rbp), %xmm1  # F_L[1]
    mulsd %xmm6, %xmm1
    movsd -240+32(%rbp), %xmm2  # F_R[1]
    movsd %xmm5, %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -200+32(%rbp), %xmm2  # U_R[1]
    movsd -200(%rbp), %xmm3  # U_L[1]
    subsd %xmm3, %xmm2
    movsd %xmm6, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm6, %xmm2
    subsd %xmm5, %xmm2
    divsd %xmm2, %xmm1
    
    # Component 2: y-momentum
    movsd -248(%rbp), %xmm2  # F_L[2]
    mulsd %xmm6, %xmm2
    movsd -248+32(%rbp), %xmm3  # F_R[2]
    movsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm2
    movsd -208+32(%rbp), %xmm3  # U_R[2]
    movsd -208(%rbp), %xmm4  # U_L[2]
    subsd %xmm4, %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm6, %xmm3
    subsd %xmm5, %xmm3
    divsd %xmm3, %xmm2
    
    # Component 3: z-momentum
    movsd -256(%rbp), %xmm3  # F_L[3]
    mulsd %xmm6, %xmm3
    movsd -256+32(%rbp), %xmm4  # F_R[3]
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    subsd %xmm7, %xmm3
    movsd -216+32(%rbp), %xmm4  # U_R[3]
    movsd -216(%rbp), %xmm7  # U_L[3]
    subsd %xmm7, %xmm4
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7
    mulsd %xmm7, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm6, %xmm4
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm3
    
    # Component 4: energy
    movsd -224+32(%rbp), %xmm4  # F_L[4]
    mulsd %xmm6, %xmm4
    movsd -256+40(%rbp), %xmm7  # F_R[4]
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm4
    movsd -224+32(%rbp)+8, %xmm7  # U_R[4]
    movsd -224(%rbp), %xmm9  # U_L[4]
    subsd %xmm9, %xmm7
    movsd %xmm6, %xmm9
    mulsd %xmm5, %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm4
    movsd %xmm6, %xmm7
    subsd %xmm5, %xmm7
    divsd %xmm7, %xmm4
    
    jmp .write_flux
    
.hllc_solver:
    movsd -160(%rbp), %xmm1  # SL
    xorpd %xmm2, %xmm2
    cmpltsd %xmm2, %xmm1     # 0 <= SL?
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .hllc_sl_check
    
    # SL >= 0: F = F_L
    movsd -232(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    movsd -256(%rbp), %xmm3
    movsd -224+32(%rbp), %xmm4
    jmp .write_flux
    
.hllc_sl_check:
    movsd -160(%rbp), %xmm5  # SL
    movsd -168(%rbp), %xmm6  # SR
    movsd -96(%rbp), %xmm7   # u_R
    movsd -40(%rbp), %xmm8   # u_L
    
    # qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) /
    #      (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    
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
    movsd %xmm2, -168+32(%rbp)  # qs at offset
    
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
    movsd %xmm1, -160+32(%rbp)  # ps at offset
    
    # Check if qs >= 0
    xorpd %xmm3, %xmm3
    movsd %xmm2, %xmm4
    cmpltsd %xmm3, %xmm4     # qs < 0?
    movmskpd %xmm4, %eax
    test %eax, %eax
    jnz .hllc_qs_neg
    
    # qs >= 0: K <- L, S <- SL
    movsd %xmm5, %xmm7       # SL
    movsd -40(%rbp), %xmm8   # u_L
    movsd -32(%rbp), %xmm9   # rho_L
    movsd -48(%rbp), %xmm10  # v_L
    movsd -56(%rbp), %xmm11  # w_L
    movsd -176(%rbp), %xmm12 # E_L
    movsd -64(%rbp), %xmm13  # p_L
    jmp .hllc_compute_us
    
.hllc_qs_neg:
    # Check if SR >= 0
    xorpd %xmm3, %xmm3
    cmpltsd %xmm3, %xmm6     # 0 < SR?
    movmskpd %xmm3, %eax
    test %eax, %eax
    jz .hllc_sr_neg
    
    # SR >= 0: K <- R, S <- SR
    movsd %xmm6, %xmm7       # SR
    movsd -96(%rbp), %xmm8   # u_R
    movsd -88(%rbp), %xmm9   # rho_R
    movsd -104(%rbp), %xmm10 # v_R
    movsd -112(%rbp), %xmm11 # w_R
    movsd -184(%rbp), %xmm12 # E_R
    movsd -120(%rbp), %xmm13 # p_R
    jmp .hllc_compute_us
    
.hllc_sr_neg:
    # SR < 0: F = F_R
    movsd -232+32(%rbp), %xmm0
    movsd -240+32(%rbp), %xmm1
    movsd -248+32(%rbp), %xmm2
    movsd -256+32(%rbp), %xmm3
    movsd -256+40(%rbp), %xmm4
    jmp .write_flux
    
.hllc_compute_us:
    # xmm7 = S, xmm8 = u_K, xmm9 = rho_K, xmm10 = v_K, xmm11 = w_K
    # xmm12 = E_K, xmm13 = p_K
    # qs at -168+32(%rbp), ps at -160+32(%rbp)
    
    movsd %xmm7, %xmm1
    subsd %xmm8, %xmm1       # S - u_K
    movsd %xmm1, -152+32(%rbp)  # d
    
    # Us[0] = rho_K * (S - u_K) / d
    movsd -152+32(%rbp), %xmm1
    movsd %xmm1, %xmm2
    divsd %xmm1, %xmm2       # d/d = 1.0
    mulsd %xmm9, %xmm2       # rho_K * (S - u_K) / d
    movsd %xmm2, -136+32(%rbp)
    
    # Us[1] = rho_K * (S - u_K) / d * qs
    movsd -168+32(%rbp), %xmm2  # qs
    mulsd %xmm2, %xmm2       # Actually need qs
    movsd -168+32(%rbp), %xmm2
    movsd %xmm9, %xmm3
    movsd -152+32(%rbp), %xmm4
    movsd %xmm3, %xmm14
    mulsd %xmm4, %xmm14      # rho_K * (S - u_K)
    divsd -152+32(%rbp), %xmm14  # divide by d
    mulsd %xmm2, %xmm14      # multiply by qs
    movsd %xmm14, -128+32(%rbp)
    
    # Us[2] = rho_K * v_K * (S - u_K) / d
    movsd %xmm9, %xmm3
    mulsd %xmm10, %xmm3      # rho_K * v_K
    movsd -152+32(%rbp), %xmm4
    mulsd %xmm4, %xmm3       # rho_K * v_K * (S - u_K)
    divsd -152+32(%rbp), %xmm3  # divide by d
    movsd %xmm3, -120+32(%rbp)
    
    # Us[3] = rho_K * w_K * (S - u_K) / d
    movsd %xmm9, %xmm3
    mulsd %xmm11, %xmm3      # rho_K * w_K
    movsd -152+32(%rbp), %xmm4
    mulsd %xmm4, %xmm3       # rho_K * w_K * (S - u_K)
    divsd -152+32(%rbp), %xmm3  # divide by d
    movsd %xmm3, -112+32(%rbp)
    
    # Us[4] = E_K * (S - u_K) / d + (ps*qs - p_K*u_K) / d
    movsd %xmm12, %xmm2
    movsd -152+32(%rbp), %xmm3
    mulsd %xmm3, %xmm2       # E_K * (S - u_K)
    movsd -160+32(%rbp), %xmm3  # ps
    movsd -168+32(%rbp), %xmm4  # qs
    mulsd %xmm4, %xmm3       # ps * qs
    movsd %xmm13, %xmm4
    movsd %xmm8, %xmm5
    mulsd %xmm5, %xmm4       # p_K * u_K
    subsd %xmm4, %xmm3       # ps*qs - p_K*u_K
    addsd %xmm3, %xmm2       # E_K*(S-u_K) + (ps*qs - p_K*u_K)
    movsd -152+32(%rbp), %xmm3
    divsd %xmm3, %xmm2       # divide by d
    movsd %xmm2, -104+32(%rbp)
    
    # F = F_K + S * (Us - U_K)
    # Get F_K
    cmpsd %xmm8, -40(%rbp)   # u_L == xmm8?
    movsd %xmm7, %xmm2       # S in xmm2
    
    # Check if this is L or R state
    movsd -40(%rbp), %xmm3
    cmpsd %xmm3, %xmm8
    movmskpd %xmm3, %eax
    test %eax, %eax
    
    # Simplified: just compute based on qs value
    movsd -168+32(%rbp), %xmm1  # qs
    xorpd %xmm2, %xmm2
    
    # Component 0
    movsd %xmm7, %xmm3       # S
    movsd -136+32(%rbp), %xmm4  # Us[0]
    movsd %xmm9, %xmm5
    subsd %xmm5, %xmm4       # Us[0] - rho_K
    mulsd %xmm3, %xmm4       # S * (Us[0] - U_K[0])
    
    # Choose F_L or F_R
    xorpd %xmm2, %xmm2
    cmpltsd %xmm2, %xmm1     # qs >= 0?
    movmskpd %xmm2, %eax
    test %eax, %eax
    jz .use_f_l
    
    # Use F_R
    movsd -232+32(%rbp), %xmm0
    movsd -240+32(%rbp), %xmm1
    movsd -248+32(%rbp), %xmm2
    movsd -256+32(%rbp), %xmm3
    movsd -256+40(%rbp), %xmm10
    jmp .add_star_term
    
.use_f_l:
    movsd -232(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    movsd -256(%rbp), %xmm3
    movsd -224+32(%rbp), %xmm10
    
.add_star_term:
    # Now add S*(Us - U_K) to each component
    movsd %xmm7, %xmm11      # S
    
    # Comp 0: mass
    movsd -136+32(%rbp), %xmm4  # Us[0]
    subsd %xmm9, %xmm4       # Us[0] - rho_K
    mulsd %xmm11, %xmm4      # S * (Us[0] - U_K[0])
    addsd %xmm4, %xmm0
    
    # Comp 1: x-momentum
    movsd -128+32(%rbp), %xmm4  # Us[1]
    movsd %xmm9, %xmm5
    movsd %xmm8, %xmm6
    mulsd %xmm6, %xmm5       # rho_K * u_K
    subsd %xmm5, %xmm4       # Us[1] - U_K[1]
    mulsd %xmm11, %xmm4      # S * (Us[1] - U_K[1])
    addsd %xmm4, %xmm1
    
    # Comp 2: y-momentum
    movsd -120+32(%rbp), %xmm4  # Us[2]
    movsd %xmm9, %xmm5
    mulsd %xmm10, %xmm5      # rho_K * v_K
    subsd %xmm5, %xmm4       # Us[2] - U_K[2]
    mulsd %xmm11, %xmm4      # S * (Us[2] - U_K[2])
    addsd %xmm4, %xmm2
    
    # Comp 3: z-momentum
    movsd -112+32(%rbp), %xmm4  # Us[3]
    movsd %xmm9, %xmm5
    movsd -112(%rbp), %xmm14 # w_K (reload if needed)
    mulsd %xmm14, %xmm5      # rho_K * w_K
    subsd %xmm5, %xmm4       # Us[3] - U_K[3]
    mulsd %xmm11, %xmm4      # S * (Us[3] - U_K[3])
    addsd %xmm4, %xmm3
    
    # Comp 4: energy
    movsd -104+32(%rbp), %xmm4  # Us[4]
    subsd %xmm12, %xmm4      # Us[4] - E_K
    mulsd %xmm11, %xmm4      # S * (Us[4] - E_K)
    addsd %xmm4, %xmm10
    
    movsd %xmm10, %xmm4
    
.write_flux:
    # xmm0, xmm1, xmm2, xmm3, xmm4 contain flux components
    imul $40, %r11           # 5 * 8 * f
    mov %r10, %rcx
    
    movsd %xmm0, (%rcx, %r11)
    movsd %xmm1, 8(%rcx, %r11)
    movsd %xmm2, 16(%rcx, %r11)
    movsd %xmm3, 24(%rcx, %r11)
    movsd %xmm4, 32(%rcx, %r11)
    
    inc %r11
    jmp .face_loop
    
.write_zero_flux:
    imul $40, %r11           # 5 * 8 * f
    mov %r10, %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx, %r11)
    movsd %xmm0, 8(%rcx, %r11)
    movsd %xmm0, 16(%rcx, %r11)
    movsd %xmm0, 24(%rcx, %r11)
    movsd %xmm0, 32(%rcx, %r11)
    
    inc %r11
    jmp .face_loop
    
.done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC1:
    .double 0.5
