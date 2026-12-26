.section .rodata
.align 8
.LC0:
    .double 0.5

.text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    # Arguments: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    
    # Load constant 0.5 into xmm15 for reuse
    lea .LC0(%rip), %r11
    movsd (%r11), %xmm15
    
    movsd %xmm0, -8(%rbp)      # Save tiny
    
    xorq %r10, %r10            # f = 0
    
.Lface_loop:
    cmpq %rdi, %r10
    jg .Lend_loop
    
    # Load left state from qp[7*f] (f-1 right face = f left face)
    movq %r10, %rax
    imulq $56, %rax
    leaq (%rdx, %rax), %r11
    
    movsd (%r11), %xmm1        # rho_L
    movsd 8(%r11), %xmm2       # u_L
    movsd 16(%r11), %xmm3      # v_L
    movsd 24(%r11), %xmm4      # w_L
    movsd 32(%r11), %xmm5      # p_L
    movsd 40(%r11), %xmm6      # gamma_L
    movsd 48(%r11), %xmm7      # re_L
    
    movsd %xmm1, -16(%rbp)     # rho_L
    movsd %xmm2, -24(%rbp)     # u_L
    movsd %xmm3, -32(%rbp)     # v_L
    movsd %xmm4, -40(%rbp)     # w_L
    movsd %xmm5, -48(%rbp)     # p_L
    movsd %xmm6, -56(%rbp)     # gamma_L
    movsd %xmm7, -64(%rbp)     # re_L
    
    # Load right state from qm[7*(f+1)]
    movq %r10, %rax
    addq $1, %rax
    imulq $56, %rax
    leaq (%rsi, %rax), %r11
    
    movsd (%r11), %xmm1        # rho_R
    movsd 8(%r11), %xmm2       # u_R
    movsd 16(%r11), %xmm3      # v_R
    movsd 24(%r11), %xmm4      # w_R
    movsd 32(%r11), %xmm5      # p_R
    movsd 40(%r11), %xmm6      # gamma_R
    movsd 48(%r11), %xmm7      # re_R
    
    movsd %xmm1, -72(%rbp)     # rho_R
    movsd %xmm2, -80(%rbp)     # u_R
    movsd %xmm3, -88(%rbp)     # v_R
    movsd %xmm4, -96(%rbp)     # w_R
    movsd %xmm5, -104(%rbp)    # p_R
    movsd %xmm6, -112(%rbp)    # gamma_R
    movsd %xmm7, -120(%rbp)    # re_R
    
    # Check tiny violation: if any of rho_L, rho_R, p_L, p_R in (0, tiny)
    xorpd %xmm0, %xmm0
    
    # Check rho_L
    movsd -16(%rbp), %xmm1
    cmpsd $6, %xmm0, %xmm1     # rho_L > 0?
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jz .Ltiny_check_rho_r
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1     # rho_L < tiny?
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jnz .Ltiny_zero
    
.Ltiny_check_rho_r:
    xorpd %xmm0, %xmm0
    movsd -72(%rbp), %xmm1
    cmpsd $6, %xmm0, %xmm1
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jz .Ltiny_check_p_l
    movsd -8(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jnz .Ltiny_zero
    
.Ltiny_check_p_l:
    xorpd %xmm0, %xmm0
    movsd -48(%rbp), %xmm1
    cmpsd $6, %xmm0, %xmm1
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jz .Ltiny_check_p_r
    movsd -8(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jnz .Ltiny_zero
    
.Ltiny_check_p_r:
    xorpd %xmm0, %xmm0
    movsd -104(%rbp), %xmm1
    cmpsd $6, %xmm0, %xmm1
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jz .Ltiny_ok
    movsd -8(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jnz .Ltiny_zero
    
.Ltiny_ok:
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd -56(%rbp), %xmm1     # gamma_L
    movsd -48(%rbp), %xmm2     # p_L
    mulsd %xmm2, %xmm1
    movsd -16(%rbp), %xmm2     # rho_L
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -128(%rbp)    # c_L
    
    movsd -112(%rbp), %xmm1    # gamma_R
    movsd -104(%rbp), %xmm2    # p_R
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2     # rho_R
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -136(%rbp)    # c_R
    
    # Wave speeds: SL = min(u_L - c_L, u_R - c_R), SR = max(u_L + c_L, u_R + c_R)
    movsd -24(%rbp), %xmm1     # u_L
    movsd -128(%rbp), %xmm2    # c_L
    subsd %xmm2, %xmm1         # u_L - c_L
    movsd -80(%rbp), %xmm2     # u_R
    movsd -136(%rbp), %xmm3    # c_R
    subsd %xmm3, %xmm2         # u_R - c_R
    minsd %xmm2, %xmm1
    movsd %xmm1, -144(%rbp)    # SL
    
    movsd -24(%rbp), %xmm1     # u_L
    movsd -128(%rbp), %xmm2    # c_L
    addsd %xmm2, %xmm1         # u_L + c_L
    movsd -80(%rbp), %xmm2     # u_R
    movsd -136(%rbp), %xmm3    # c_R
    addsd %xmm3, %xmm2         # u_R + c_R
    maxsd %xmm2, %xmm1
    movsd %xmm1, -152(%rbp)    # SR
    
    # Compute E = 0.5*rho*(u^2+v^2+w^2) + re
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm15, %xmm1        # multiply by 0.5
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -160(%rbp)    # E_L
    
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm15, %xmm1        # multiply by 0.5
    movsd -120(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -168(%rbp)    # E_R
    
    # Compute fluxes F_L and F_R
    # F_L[0] = rho_L*u_L
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -176(%rbp)
    
    # F_L[1] = rho_L*u_L^2 + p_L
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -184(%rbp)
    
    # F_L[2] = rho_L*u_L*v_L
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -192(%rbp)
    
    # F_L[3] = rho_L*u_L*w_L
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -200(%rbp)
    
    # F_L[4] = (E_L+p_L)*u_L
    movsd -160(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -208(%rbp)
    
    # F_R[0] = rho_R*u_R
    movsd -72(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -216(%rbp)
    
    # F_R[1] = rho_R*u_R^2 + p_R
    movsd -72(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -104(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -224(%rbp)
    
    # F_R[2] = rho_R*u_R*v_R
    movsd -72(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -232(%rbp)
    
    # F_R[3] = rho_R*u_R*w_R
    movsd -72(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -240(%rbp)
    
    # F_R[4] = (E_R+p_R)*u_R
    movsd -168(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -248(%rbp)
    
    # Decide HLLE vs HLLC
    testl %r8d, %r8d
    jz .Lhllc_path
    
    # Check if either adjacent cell has a shock
    movq (%rcx, %r10, 8), %rax       # shock[f]
    orq 8(%rcx, %r10, 8), %rax       # shock[f+1]
    testq %rax, %rax
    jz .Lhllc_path
    
    # HLLE path
    movsd -144(%rbp), %xmm1   # SL
    xorpd %xmm0, %xmm0
    cmpsd $13, %xmm0, %xmm1   # SL >= 0?
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jnz .Lhlle_use_fl
    
    movsd -152(%rbp), %xmm1   # SR
    xorpd %xmm0, %xmm0
    cmpsd $2, %xmm0, %xmm1    # SR <= 0?
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jnz .Lhlle_use_fr
    
    # Use HLLE formula: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd -152(%rbp), %xmm0   # SR
    movsd -144(%rbp), %xmm1   # SL
    subsd %xmm1, %xmm0        # SR - SL
    movsd %xmm0, -256(%rbp)
    
    # F[0]
    movsd -176(%rbp), %xmm1   # F_L[0]
    movsd -152(%rbp), %xmm0   # SR
    mulsd %xmm0, %xmm1
    movsd -216(%rbp), %xmm0   # F_R[0]
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm1
    movsd -152(%rbp), %xmm0   # SR
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0        # SR*SL
    movsd -72(%rbp), %xmm2    # rho_R
    movsd -16(%rbp), %xmm3    # rho_L
    subsd %xmm3, %xmm2        # rho_R - rho_L
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    movsd -256(%rbp), %xmm0   # SR - SL
    divsd %xmm0, %xmm1
    movsd %xmm1, -264(%rbp)   # F[0]
    
    # F[1]
    movsd -184(%rbp), %xmm1   # F_L[1]
    movsd -152(%rbp), %xmm0   # SR
    mulsd %xmm0, %xmm1
    movsd -224(%rbp), %xmm0   # F_R[1]
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm1
    movsd -152(%rbp), %xmm0   # SR
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0        # SR*SL
    movsd -80(%rbp), %xmm2    # u_R
    movsd -24(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # u_R - u_L
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    movsd -256(%rbp), %xmm0   # SR - SL
    divsd %xmm0, %xmm1
    movsd %xmm1, -272(%rbp)   # F[1]
    
    # F[2]
    movsd -192(%rbp), %xmm1   # F_L[2]
    movsd -152(%rbp), %xmm0   # SR
    mulsd %xmm0, %xmm1
    movsd -232(%rbp), %xmm0   # F_R[2]
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm1
    movsd -152(%rbp), %xmm0   # SR
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0        # SR*SL
    movsd -88(%rbp), %xmm2    # v_R
    movsd -32(%rbp), %xmm3    # v_L
    subsd %xmm3, %xmm2        # v_R - v_L
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    movsd -256(%rbp), %xmm0   # SR - SL
    divsd %xmm0, %xmm1
    movsd %xmm1, -280(%rbp)   # F[2]
    
    # F[3]
    movsd -200(%rbp), %xmm1   # F_L[3]
    movsd -152(%rbp), %xmm0   # SR
    mulsd %xmm0, %xmm1
    movsd -240(%rbp), %xmm0   # F_R[3]
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm1
    movsd -152(%rbp), %xmm0   # SR
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0        # SR*SL
    movsd -96(%rbp), %xmm2    # w_R
    movsd -40(%rbp), %xmm3    # w_L
    subsd %xmm3, %xmm2        # w_R - w_L
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    movsd -256(%rbp), %xmm0   # SR - SL
    divsd %xmm0, %xmm1
    movsd %xmm1, -288(%rbp)   # F[3]
    
    # F[4]
    movsd -208(%rbp), %xmm1   # F_L[4]
    movsd -152(%rbp), %xmm0   # SR
    mulsd %xmm0, %xmm1
    movsd -248(%rbp), %xmm0   # F_R[4]
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm1
    movsd -152(%rbp), %xmm0   # SR
    movsd -144(%rbp), %xmm2   # SL
    mulsd %xmm2, %xmm0        # SR*SL
    movsd -168(%rbp), %xmm2   # E_R
    movsd -160(%rbp), %xmm3   # E_L
    subsd %xmm3, %xmm2        # E_R - E_L
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    movsd -256(%rbp), %xmm0   # SR - SL
    divsd %xmm0, %xmm1
    movsd %xmm1, -296(%rbp)   # F[4]
    
    jmp .Lstore_flux
    
.Lhlle_use_fl:
    movsd -176(%rbp), %xmm1
    movsd %xmm1, -264(%rbp)
    movsd -184(%rbp), %xmm1
    movsd %xmm1, -272(%rbp)
    movsd -192(%rbp), %xmm1
    movsd %xmm1, -280(%rbp)
    movsd -200(%rbp), %xmm1
    movsd %xmm1, -288(%rbp)
    movsd -208(%rbp), %xmm1
    movsd %xmm1, -296(%rbp)
    jmp .Lstore_flux
    
.Lhlle_use_fr:
    movsd -216(%rbp), %xmm1
    movsd %xmm1, -264(%rbp)
    movsd -224(%rbp), %xmm1
    movsd %xmm1, -272(%rbp)
    movsd -232(%rbp), %xmm1
    movsd %xmm1, -280(%rbp)
    movsd -240(%rbp), %xmm1
    movsd %xmm1, -288(%rbp)
    movsd -248(%rbp), %xmm1
    movsd %xmm1, -296(%rbp)
    jmp .Lstore_flux
    
.Lhllc_path:
    # HLLC algorithm
    movsd -144(%rbp), %xmm1   # SL
    xorpd %xmm0, %xmm0
    cmpsd $14, %xmm0, %xmm1   # SL >= 0?
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jz .Lhllc_rest
    
    # SL >= 0: use F_L
    movsd -176(%rbp), %xmm1
    movsd %xmm1, -264(%rbp)
    movsd -184(%rbp), %xmm1
    movsd %xmm1, -272(%rbp)
    movsd -192(%rbp), %xmm1
    movsd %xmm1, -280(%rbp)
    movsd -200(%rbp), %xmm1
    movsd %xmm1, -288(%rbp)
    movsd -208(%rbp), %xmm1
    movsd %xmm1, -296(%rbp)
    jmp .Lstore_flux
    
.Lhllc_rest:
    # Compute qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    movsd -72(%rbp), %xmm1    # rho_R
    movsd -152(%rbp), %xmm2   # SR
    movsd -80(%rbp), %xmm3    # u_R
    subsd %xmm3, %xmm2        # SR - u_R
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm2        # rho_R * (SR - u_R)
    movsd -80(%rbp), %xmm3    # u_R
    mulsd %xmm3, %xmm2        # rho_R * u_R * (SR - u_R)
    
    movsd -16(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm3   # SL
    movsd -24(%rbp), %xmm5    # u_L
    subsd %xmm5, %xmm3        # SL - u_L
    movsd %xmm3, %xmm6
    mulsd %xmm1, %xmm3        # rho_L * (SL - u_L)
    movsd -24(%rbp), %xmm5    # u_L
    mulsd %xmm5, %xmm3        # rho_L * u_L * (SL - u_L)
    
    subsd %xmm3, %xmm2        # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    movsd -48(%rbp), %xmm3    # p_L
    movsd -104(%rbp), %xmm5   # p_R
    subsd %xmm5, %xmm3        # p_L - p_R
    addsd %xmm3, %xmm2        # numerator
    
    movsd -72(%rbp), %xmm1    # rho_R
    mulsd %xmm4, %xmm1        # rho_R * (SR - u_R)
    movsd -16(%rbp), %xmm3    # rho_L
    mulsd %xmm6, %xmm3        # rho_L * (SL - u_L)
    subsd %xmm3, %xmm1        # denominator
    
    divsd %xmm1, %xmm2        # qs
    movsd %xmm2, -304(%rbp)   # qs
    
    # Compute ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd -16(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -24(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # SL - u_L
    mulsd %xmm2, %xmm1        # rho_L * (SL - u_L)
    movsd -304(%rbp), %xmm2   # qs
    movsd -24(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # qs - u_L
    mulsd %xmm2, %xmm1        # rho_L * (SL - u_L) * (qs - u_L)
    movsd -48(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1        # ps
    movsd %xmm1, -312(%rbp)   # ps
    
    # Check sign of qs
    movsd -304(%rbp), %xmm1   # qs
    xorpd %xmm0, %xmm0
    cmpsd $13, %xmm0, %xmm1   # qs >= 0?
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jnz .Lhllc_use_l
    
    # Check SR >= 0
    movsd -152(%rbp), %xmm1   # SR
    xorpd %xmm0, %xmm0
    cmpsd $14, %xmm0, %xmm1   # SR >= 0?
    movmskpd %xmm1, %eax
    testl %eax, %eax
    jz .Lhllc_use_r_direct
    
.Lhllc_use_l:
    movl $0, -313(%rbp)        # K = L (1 byte)
    movsd -144(%rbp), %xmm1   # SL
    movsd %xmm1, -320(%rbp)   # S = SL
    jmp .Lhllc_compute
    
.Lhllc_use_r_direct:
    movsd -216(%rbp), %xmm1
    movsd %xmm1, -264(%rbp)
    movsd -224(%rbp), %xmm1
    movsd %xmm1, -272(%rbp)
    movsd -232(%rbp), %xmm1
    movsd %xmm1, -280(%rbp)
    movsd -240(%rbp), %xmm1
    movsd %xmm1, -288(%rbp)
    movsd -248(%rbp), %xmm1
    movsd %xmm1, -296(%rbp)
    jmp .Lstore_flux
    
.Lhllc_compute:
    # d = S - qs
    movsd -320(%rbp), %xmm1   # S
    movsd -304(%rbp), %xmm2   # qs
    subsd %xmm2, %xmm1        # d
    movsd %xmm1, -328(%rbp)   # d
    
    cmpl $0, -313(%rbp)        # K == L?
    jne .Lhllc_use_r_state
    
    # K = L: Us = (rho_L*(SL-u_L)/d, ..., E_L*(SL-u_L)/d + (ps*qs - p_L*u_L)/d)
    movsd -16(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -24(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # SL - u_L
    mulsd %xmm2, %xmm1        # rho_L * (SL - u_L)
    movsd -328(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1        # Us[0]
    movsd %xmm1, -336(%rbp)
    
    movsd -336(%rbp), %xmm1   # Us[0]
    movsd -304(%rbp), %xmm2   # qs
    mulsd %xmm2, %xmm1        # Us[0] * qs = Us[1]
    movsd %xmm1, -344(%rbp)
    
    movsd -16(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -24(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # SL - u_L
    mulsd %xmm2, %xmm1
    movsd -328(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm2    # v_L
    mulsd %xmm2, %xmm1        # Us[2]
    movsd %xmm1, -352(%rbp)
    
    movsd -16(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -24(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    movsd -328(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2    # w_L
    mulsd %xmm2, %xmm1        # Us[3]
    movsd %xmm1, -360(%rbp)
    
    movsd -160(%rbp), %xmm1   # E_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -24(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # SL - u_L
    mulsd %xmm2, %xmm1        # E_L * (SL - u_L)
    movsd -328(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1        # E_L * (SL - u_L) / d
    
    movsd -312(%rbp), %xmm2   # ps
    movsd -304(%rbp), %xmm3   # qs
    mulsd %xmm3, %xmm2        # ps * qs
    movsd -48(%rbp), %xmm3    # p_L
    movsd -24(%rbp), %xmm4    # u_L
    mulsd %xmm4, %xmm3        # p_L * u_L
    subsd %xmm3, %xmm2        # ps*qs - p_L*u_L
    movsd -328(%rbp), %xmm3   # d
    divsd %xmm3, %xmm2        # (ps*qs - p_L*u_L) / d
    addsd %xmm2, %xmm1        # Us[4]
    movsd %xmm1, -368(%rbp)
    
    # F = F_L + S*(Us - U_L)
    # F[0] = F_L[0] + SL*(Us[0] - rho_L)
    movsd -176(%rbp), %xmm1   # F_L[0]
    movsd -336(%rbp), %xmm2   # Us[0]
    movsd -16(%rbp), %xmm3    # rho_L
    subsd %xmm3, %xmm2        # Us[0] - rho_L
    movsd -144(%rbp), %xmm3   # SL
    mulsd %xmm3, %xmm2        # SL * (Us[0] - rho_L)
    addsd %xmm2, %xmm1        # F[0]
    movsd %xmm1, -264(%rbp)
    
    # F[1] = F_L[1] + SL*(Us[1] - rho_L*u_L)
    movsd -184(%rbp), %xmm1   # F_L[1]
    movsd -344(%rbp), %xmm2   # Us[1]
    movsd -16(%rbp), %xmm3    # rho_L
    movsd -24(%rbp), %xmm4    # u_L
    mulsd %xmm4, %xmm3        # rho_L*u_L
    subsd %xmm3, %xmm2        # Us[1] - rho_L*u_L
    movsd -144(%rbp), %xmm3   # SL
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -272(%rbp)
    
    # F[2] = F_L[2] + SL*(Us[2] - rho_L*v_L)
    movsd -192(%rbp), %xmm1   # F_L[2]
    movsd -352(%rbp), %xmm2   # Us[2]
    movsd -16(%rbp), %xmm3    # rho_L
    movsd -32(%rbp), %xmm4    # v_L
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    movsd -144(%rbp), %xmm3   # SL
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -280(%rbp)
    
    # F[3] = F_L[3] + SL*(Us[3] - rho_L*w_L)
    movsd -200(%rbp), %xmm1
    movsd -360(%rbp), %xmm2
    movsd -16(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    movsd -144(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -288(%rbp)
    
    # F[4] = F_L[4] + SL*(Us[4] - E_L)
    movsd -208(%rbp), %xmm1
    movsd -368(%rbp), %xmm2
    movsd -160(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -144(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -296(%rbp)
    
    jmp .Lstore_flux
    
.Lhllc_use_r_state:
    # K = R (similar to L but with R state and SR)
    movsd -72(%rbp), %xmm1    # rho_R
    movsd -152(%rbp), %xmm2   # SR
    movsd -80(%rbp), %xmm3    # u_R
    subsd %xmm3, %xmm2        # SR - u_R
    mulsd %xmm2, %xmm1
    movsd -328(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1
    movsd %xmm1, -336(%rbp)   # Us[0]
    
    movsd -336(%rbp), %xmm1
    movsd -304(%rbp), %xmm2   # qs
    mulsd %xmm2, %xmm1
    movsd %xmm1, -344(%rbp)   # Us[1]
    
    movsd -72(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    movsd -328(%rbp), %xmm2
    divsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2    # v_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -352(%rbp)   # Us[2]
    
    movsd -72(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    movsd -328(%rbp), %xmm2
    divsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2    # w_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -360(%rbp)   # Us[3]
    
    movsd -168(%rbp), %xmm1   # E_R
    movsd -152(%rbp), %xmm2   # SR
    movsd -80(%rbp), %xmm3    # u_R
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    movsd -328(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1
    
    movsd -312(%rbp), %xmm2   # ps
    movsd -304(%rbp), %xmm3   # qs
    mulsd %xmm3, %xmm2
    movsd -104(%rbp), %xmm3   # p_R
    movsd -80(%rbp), %xmm4    # u_R
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    movsd -328(%rbp), %xmm3   # d
    divsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -368(%rbp)   # Us[4]
    
    # F = F_R + SR*(Us - U_R)
    movsd -216(%rbp), %xmm1   # F_R[0]
    movsd -336(%rbp), %xmm2   # Us[0]
    movsd -72(%rbp), %xmm3    # rho_R
    subsd %xmm3, %xmm2
    movsd -152(%rbp), %xmm3   # SR
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -264(%rbp)
    
    movsd -224(%rbp), %xmm1
    movsd -344(%rbp), %xmm2
    movsd -72(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    movsd -152(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -272(%rbp)
    
    movsd -232(%rbp), %xmm1
    movsd -352(%rbp), %xmm2
    movsd -72(%rbp), %xmm3
    movsd -88(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    movsd -152(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -280(%rbp)
    
    movsd -240(%rbp), %xmm1
    movsd -360(%rbp), %xmm2
    movsd -72(%rbp), %xmm3
    movsd -96(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    movsd -152(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -288(%rbp)
    
    movsd -248(%rbp), %xmm1
    movsd -368(%rbp), %xmm2
    movsd -168(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -152(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -296(%rbp)
    
.Lstore_flux:
    # Store flux at index 5*f
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    
    movsd -264(%rbp), %xmm1
    movsd %xmm1, (%r11)
    movsd -272(%rbp), %xmm1
    movsd %xmm1, 8(%r11)
    movsd -280(%rbp), %xmm1
    movsd %xmm1, 16(%r11)
    movsd -288(%rbp), %xmm1
    movsd %xmm1, 24(%r11)
    movsd -296(%rbp), %xmm1
    movsd %xmm1, 32(%r11)
    
    addq $1, %r10
    jmp .Lface_loop
    
.Ltiny_zero:
    # Set flux to zero
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    
    addq $1, %r10
    jmp .Lface_loop
    
.Lend_loop:
    addq $512, %rsp
    popq %rbp
    retq
