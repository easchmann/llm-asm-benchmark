.globl spark_riemann
.text

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save tiny to stack at [rsp]
    movsd %xmm0, (%rsp)
    
    xorq %r10, %r10  # f = 0
    
.face_loop:
    cmpq %rdi, %r10
    jg .done
    
    # L state is qp[7*f], R state is qm[7*(f+1)]
    leaq (%r10, %r10, 2), %rax    # f*3
    leaq (%r10, %rax, 4), %rax    # f*7
    salq $3, %rax                 # f*7*8
    
    leaq 1(%r10), %rbx
    leaq (%rbx, %rbx, 2), %rbx    # (f+1)*3
    leaq (%rbx, %rbx, 4), %rbx    # (f+1)*7
    salq $3, %rbx                 # (f+1)*7*8
    
    # Load L state from qp[7*f+v]
    movsd (%rdx, %rax), %xmm1        # rho_L
    movsd 8(%rdx, %rax), %xmm2       # u_L
    movsd 16(%rdx, %rax), %xmm3      # v_L
    movsd 24(%rdx, %rax), %xmm4      # w_L
    movsd 32(%rdx, %rax), %xmm5      # p_L
    movsd 40(%rdx, %rax), %xmm6      # gamma_L
    movsd 48(%rdx, %rax), %xmm7      # re_L
    
    # Load R state from qm[7*(f+1)+v]
    movsd (%rsi, %rbx), %xmm8        # rho_R
    movsd 8(%rsi, %rbx), %xmm9       # u_R
    movsd 16(%rsi, %rbx), %xmm10     # v_R
    movsd 24(%rsi, %rbx), %xmm11     # w_R
    movsd 32(%rsi, %rbx), %xmm12     # p_R
    movsd 40(%rsi, %rbx), %xmm13     # gamma_R
    movsd 48(%rsi, %rbx), %xmm14     # re_R
    
    # Check tiny condition - if any of rho_L, rho_R, p_L, p_R in (0, tiny)
    movsd (%rsp), %xmm0  # tiny
    
    xorpd %xmm15, %xmm15
    comisd %xmm0, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm15
    jbe .zero_flux
    
    comisd %xmm0, %xmm8
    jbe .zero_flux
    comisd %xmm8, %xmm15
    jbe .zero_flux
    
    comisd %xmm0, %xmm5
    jbe .zero_flux
    comisd %xmm5, %xmm15
    jbe .zero_flux
    
    comisd %xmm0, %xmm12
    jbe .zero_flux
    comisd %xmm12, %xmm15
    jbe .zero_flux
    
    # Save primitive values to stack
    subq $160, %rsp
    movsd %xmm1, (%rsp)      # rho_L
    movsd %xmm2, 8(%rsp)     # u_L
    movsd %xmm3, 16(%rsp)    # v_L
    movsd %xmm4, 24(%rsp)    # w_L
    movsd %xmm5, 32(%rsp)    # p_L
    movsd %xmm6, 40(%rsp)    # gamma_L
    movsd %xmm7, 48(%rsp)    # re_L
    movsd %xmm8, 56(%rsp)    # rho_R
    movsd %xmm9, 64(%rsp)    # u_R
    movsd %xmm10, 72(%rsp)   # v_R
    movsd %xmm11, 80(%rsp)   # w_R
    movsd %xmm12, 88(%rsp)   # p_R
    movsd %xmm13, 96(%rsp)   # gamma_R
    movsd %xmm14, 104(%rsp)  # re_R
    
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)   # c_L
    
    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)   # c_R
    
    # Compute SL = min(u_L - c_L, u_R - c_R)
    movsd 112(%rsp), %xmm0
    subsd %xmm0, %xmm2       # u_L - c_L
    movsd 120(%rsp), %xmm0
    subsd %xmm0, %xmm9       # u_R - c_R
    comisd %xmm9, %xmm2
    jle .use_sl1
    movsd %xmm9, %xmm2
.use_sl1:
    movsd %xmm2, 128(%rsp)   # SL
    
    # Compute SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm2     # u_L
    movsd 112(%rsp), %xmm0
    addsd %xmm0, %xmm2       # u_L + c_L
    movsd 64(%rsp), %xmm9    # u_R
    movsd 120(%rsp), %xmm0
    addsd %xmm0, %xmm9       # u_R + c_R
    comisd %xmm2, %xmm9
    jge .use_sr1
    movsd %xmm2, %xmm9
.use_sr1:
    movsd %xmm9, 136(%rsp)   # SR
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd 8(%rsp), %xmm0     # u_L
    mulsd %xmm0, %xmm0       # u_L^2
    movsd 16(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm1       # v_L^2
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm1       # w_L^2
    addsd %xmm1, %xmm0
    movsd 0(%rsp), %xmm1     # rho_L
    mulsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%rsp), %xmm0    # re_L
    movsd %xmm0, 144(%rsp)   # E_L
    
    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd 64(%rsp), %xmm0    # u_R
    mulsd %xmm0, %xmm0       # u_R^2
    movsd 72(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm1       # v_R^2
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm1       # w_R^2
    addsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1    # rho_R
    mulsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd 104(%rsp), %xmm0   # re_R
    movsd %xmm0, 152(%rsp)   # E_R
    
    # Check if using HLLE or HLLC
    cmpq $0, %r8
    je .use_hllc_method
    
    # Check shock array
    movq %r10, %rax
    movq -8(%rcx, %rax, 8), %rbx   # shock[f]
    cmpq $0, %rbx
    jne .use_hlle_method
    
    movq (%rcx, %rax, 8), %rbx     # shock[f+1]
    cmpq $0, %rbx
    jne .use_hlle_method
    
.use_hllc_method:
    movsd 128(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .hllc_not_positive_sl
    
    # SL >= 0, use F_L
    jmp .hllc_use_fl
    
.hllc_not_positive_sl:
    movsd 136(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jge .hllc_middle
    
    # SR < 0, use F_R
    jmp .hllc_use_fr
    
.hllc_middle:
    # Compute qs and ps
    movsd 136(%rsp), %xmm0   # SR
    movsd 64(%rsp), %xmm1    # u_R
    subsd %xmm1, %xmm0       # SR - u_R
    
    movsd 128(%rsp), %xmm2   # SL
    movsd 8(%rsp), %xmm3     # u_L
    subsd %xmm3, %xmm2       # SL - u_L
    
    movsd 56(%rsp), %xmm4    # rho_R
    movsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5       # rho_R * (SR - u_R)
    
    movsd 0(%rsp), %xmm6     # rho_L
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7       # rho_L * (SL - u_L)
    
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8       # denom = rho_R*(SR-u_R) - rho_L*(SL-u_L)
    
    movsd 64(%rsp), %xmm9    # u_R
    movsd %xmm5, %xmm10
    mulsd %xmm9, %xmm10      # rho_R*(SR-u_R)*u_R
    
    movsd 8(%rsp), %xmm11    # u_L
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12     # rho_L*(SL-u_L)*u_L
    
    movsd %xmm10, %xmm13
    subsd %xmm12, %xmm13     # rho_R*(SR-u_R)*u_R - rho_L*(SL-u_L)*u_L
    
    movsd 32(%rsp), %xmm14   # p_L
    movsd 88(%rsp), %xmm15   # p_R
    subsd %xmm15, %xmm14
    addsd %xmm14, %xmm13     # numerator for qs
    
    divsd %xmm8, %xmm13      # qs
    movsd %xmm13, 160(%rsp)  # save qs
    
    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd 160(%rsp), %xmm0   # qs
    movsd 8(%rsp), %xmm1     # u_L
    subsd %xmm1, %xmm0       # qs - u_L
    movsd 128(%rsp), %xmm1   # SL
    movsd 8(%rsp), %xmm2     # u_L
    subsd %xmm2, %xmm1       # SL - u_L
    mulsd %xmm1, %xmm0
    movsd 0(%rsp), %xmm1     # rho_L
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0    # p_L
    movsd %xmm0, 168(%rsp)   # ps
    
    movsd 160(%rsp), %xmm0   # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hllc_use_ql
    
    movsd 136(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jge .hllc_use_qr
    
    # SR < 0, use F_R
    jmp .hllc_use_fr
    
.hllc_use_qr:
    # Use right state with qs
    movsd 136(%rsp), %xmm0   # SR
    movsd 160(%rsp), %xmm1   # qs
    subsd %xmm1, %xmm0       # d = SR - qs
    movsd %xmm0, 176(%rsp)   # d
    
    # Compute U_R* and F_R
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 136(%rsp), %xmm1   # SR
    movsd 64(%rsp), %xmm2    # u_R
    subsd %xmm2, %xmm1       # SR - u_R
    divsd 176(%rsp), %xmm1   # (SR - u_R) / d
    mulsd %xmm0, %xmm1       # rho_R * (SR - u_R) / d
    movsd %xmm1, 184(%rsp)   # rho_R_star
    
    # Us[1] = rho_star * qs
    movsd 184(%rsp), %xmm0   # rho_R_star
    movsd 160(%rsp), %xmm1   # qs
    mulsd %xmm1, %xmm0
    movsd %xmm0, 192(%rsp)   # U_star[1]
    
    # Us[2] = rho_star * v_R
    movsd 184(%rsp), %xmm0   # rho_R_star
    movsd 72(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 200(%rsp)   # U_star[2]
    
    # Us[3] = rho_star * w_R
    movsd 184(%rsp), %xmm0   # rho_R_star
    movsd 80(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 208(%rsp)   # U_star[3]
    
    # Us[4] = E_R * (SR - u_R) / d + (ps*qs - p_R*u_R) / d
    movsd 152(%rsp), %xmm0   # E_R
    movsd 136(%rsp), %xmm1   # SR
    movsd 64(%rsp), %xmm2    # u_R
    subsd %xmm2, %xmm1       # SR - u_R
    mulsd %xmm1, %xmm0
    divsd 176(%rsp), %xmm0   # E_R * (SR - u_R) / d
    
    movsd 168(%rsp), %xmm1   # ps
    movsd 160(%rsp), %xmm2   # qs
    mulsd %xmm2, %xmm1       # ps * qs
    
    movsd 88(%rsp), %xmm2    # p_R
    movsd 64(%rsp), %xmm3    # u_R
    mulsd %xmm3, %xmm2       # p_R * u_R
    subsd %xmm2, %xmm1       # ps*qs - p_R*u_R
    divsd 176(%rsp), %xmm1   # (ps*qs - p_R*u_R) / d
    addsd %xmm1, %xmm0
    movsd %xmm0, 216(%rsp)   # U_star[4]
    
    jmp .hllc_compute_flux_from_star
    
.hllc_use_ql:
    # Use left state with qs
    movsd 128(%rsp), %xmm0   # SL
    movsd 160(%rsp), %xmm1   # qs
    subsd %xmm1, %xmm0       # d = SL - qs
    movsd %xmm0, 176(%rsp)   # d
    
    # Compute U_L* and F_L
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 128(%rsp), %xmm1   # SL
    movsd 8(%rsp), %xmm2     # u_L
    subsd %xmm2, %xmm1       # SL - u_L
    divsd 176(%rsp), %xmm1   # (SL - u_L) / d
    mulsd %xmm0, %xmm1       # rho_L * (SL - u_L) / d
    movsd %xmm1, 184(%rsp)   # rho_L_star
    
    # Us[1] = rho_star * qs
    movsd 184(%rsp), %xmm0   # rho_L_star
    movsd 160(%rsp), %xmm1   # qs
    mulsd %xmm1, %xmm0
    movsd %xmm0, 192(%rsp)   # U_star[1]
    
    # Us[2] = rho_star * v_L
    movsd 184(%rsp), %xmm0   # rho_L_star
    movsd 16(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 200(%rsp)   # U_star[2]
    
    # Us[3] = rho_star * w_L
    movsd 184(%rsp), %xmm0   # rho_L_star
    movsd 24(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 208(%rsp)   # U_star[3]
    
    # Us[4] = E_L * (SL - u_L) / d + (ps*qs - p_L*u_L) / d
    movsd 144(%rsp), %xmm0   # E_L
    movsd 128(%rsp), %xmm1   # SL
    movsd 8(%rsp), %xmm2     # u_L
    subsd %xmm2, %xmm1       # SL - u_L
    mulsd %xmm1, %xmm0
    divsd 176(%rsp), %xmm0   # E_L * (SL - u_L) / d
    
    movsd 168(%rsp), %xmm1   # ps
    movsd 160(%rsp), %xmm2   # qs
    mulsd %xmm2, %xmm1       # ps * qs
    
    movsd 32(%rsp), %xmm2    # p_L
    movsd 8(%rsp), %xmm3     # u_L
    mulsd %xmm3, %xmm2       # p_L * u_L
    subsd %xmm2, %xmm1       # ps*qs - p_L*u_L
    divsd 176(%rsp), %xmm1   # (ps*qs - p_L*u_L) / d
    addsd %xmm1, %xmm0
    movsd %xmm0, 216(%rsp)   # U_star[4]
    
    movsd 128(%rsp), %xmm15  # SL (will use as S)
    jmp .hllc_compute_flux_from_star
    
.hllc_compute_flux_from_star:
    # For ql case, S = SL; for qr case, S = SR
    movsd 160(%rsp), %xmm1   # qs
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jge .hllc_case_ql_s
    
    movsd 136(%rsp), %xmm15  # SR (S for right case)
    jmp .hllc_flux_compute
    
.hllc_case_ql_s:
    movsd 128(%rsp), %xmm15  # SL (S for left case)
    
.hllc_flux_compute:
    # F = F_K + S*(Us - U_K)
    # First compute F_L or F_R based on which state we used
    
    movsd 160(%rsp), %xmm1   # qs
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jge .hllc_flux_left_state
    
    # Right state
    # F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R + p_R)*u_R)
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0       # rho_R * u_R -> F[0]
    movsd %xmm0, 224(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0       # rho_R * u_R^2
    addsd 88(%rsp), %xmm0    # + p_R -> F[1]
    movsd %xmm0, 232(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm0       # rho_R * u_R * v_R -> F[2]
    movsd %xmm0, 240(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm0       # rho_R * u_R * w_R -> F[3]
    movsd %xmm0, 248(%rsp)
    
    movsd 152(%rsp), %xmm0   # E_R
    addsd 88(%rsp), %xmm0    # E_R + p_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0       # (E_R + p_R) * u_R -> F[4]
    movsd %xmm0, 256(%rsp)
    
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    movsd 56(%rsp), %xmm0    # U[0]
    movsd %xmm0, 264(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0       # U[1]
    movsd %xmm0, 272(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 72(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm0       # U[2]
    movsd %xmm0, 280(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 80(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm0       # U[3]
    movsd %xmm0, 288(%rsp)
    
    movsd 152(%rsp), %xmm0   # U[4] = E_R
    movsd %xmm0, 296(%rsp)
    
    jmp .hllc_flux_finalize
    
.hllc_flux_left_state:
    # F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L)
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0       # rho_L * u_L -> F[0]
    movsd %xmm0, 224(%rsp)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0       # rho_L * u_L^2
    addsd 32(%rsp), %xmm0    # + p_L -> F[1]
    movsd %xmm0, 232(%rsp)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm0       # rho_L * u_L * v_L -> F[2]
    movsd %xmm0, 240(%rsp)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm0       # rho_L * u_L * w_L -> F[3]
    movsd %xmm0, 248(%rsp)
    
    movsd 144(%rsp), %xmm0   # E_L
    addsd 32(%rsp), %xmm0    # E_L + p_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0       # (E_L + p_L) * u_L -> F[4]
    movsd %xmm0, 256(%rsp)
    
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd 0(%rsp), %xmm0     # U[0]
    movsd %xmm0, 264(%rsp)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0       # U[1]
    movsd %xmm0, 272(%rsp)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 16(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm0       # U[2]
    movsd %xmm0, 280(%rsp)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 24(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm0       # U[3]
    movsd %xmm0, 288(%rsp)
    
    movsd 144(%rsp), %xmm0   # U[4] = E_L
    movsd %xmm0, 296(%rsp)
    
.hllc_flux_finalize:
    # Compute F = F_K + S * (U_star - U_K)
    movq $0, %rbx
    
.hllc_flux_loop:
    cmpq $5, %rbx
    jge .hllc_flux_done
    
    movsd 224(%rsp, %rbx, 8), %xmm0   # F_K[i]
    movsd 184(%rsp, %rbx, 8), %xmm1   # U_star[i]
    movsd 264(%rsp, %rbx, 8), %xmm2   # U_K[i]
    subsd %xmm2, %xmm1               # U_star[i] - U_K[i]
    mulsd %xmm15, %xmm1              # S * (U_star[i] - U_K[i])
    addsd %xmm1, %xmm0               # F = F_K + S*(U_star - U_K)
    
    movq %r10, %rax
    imulq $40, %rax                  # flux offset: 5 * f * 8
    movsd %xmm0, (%r9, %rax, 1)
    
    incq %rbx
    addq $8, %rax
    jmp .hllc_flux_loop
    
.hllc_flux_done:
    addq $160, %rsp
    jmp .next_face
    
.hllc_use_fl:
    # F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L)
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm0, (%r9, %rax)   # flux[0]
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %rax)  # flux[1]
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r9, %rax) # flux[2]
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r9, %rax) # flux[3]
    
    movsd 144(%rsp), %xmm0   # E_L
    addsd 32(%rsp), %xmm0
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax) # flux[4]
    
    addq $160, %rsp
    jmp .next_face
    
.hllc_use_fr:
    # F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R + p_R)*u_R)
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm0, (%r9, %rax)   # flux[0]
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %rax)  # flux[1]
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r9, %rax) # flux[2]
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r9, %rax) # flux[3]
    
    movsd 152(%rsp), %xmm0   # E_R
    addsd 88(%rsp), %xmm0
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax) # flux[4]
    
    addq $160, %rsp
    jmp .next_face
    
.use_hlle_method:
    movsd 128(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .hlle_not_positive
    
    # SL > 0, use F_L
    jmp .hlle_use_fl
    
.hlle_not_positive:
    movsd 136(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jge .hlle_middle
    
    # SR < 0, use F_R
    jmp .hlle_use_fr
    
.hlle_middle:
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd 136(%rsp), %xmm0   # SR
    movsd 128(%rsp), %xmm1   # SL
    subsd %xmm1, %xmm0       # SR - SL
    movsd %xmm0, 160(%rsp)   # denominator
    
    # Compute F_L
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0       # rho_L*u_L
    movsd 136(%rsp), %xmm2   # SR
    mulsd %xmm2, %xmm0       # SR * rho_L*u_L
    movsd %xmm0, 168(%rsp)   # SR*F_L[0]
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0    # rho_L*u_L^2 + p_L
    movsd 136(%rsp), %xmm2   # SR
    mulsd %xmm2, %xmm0
    movsd %xmm0, 176(%rsp)   # SR*F_L[1]
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm0
    movsd 136(%rsp), %xmm2   # SR
    mulsd %xmm2, %xmm0
    movsd %xmm0, 184(%rsp)   # SR*F_L[2]
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm0
    movsd 136(%rsp), %xmm2   # SR
    mulsd %xmm2, %xmm0
    movsd %xmm0, 192(%rsp)   # SR*F_L[3]
    
    movsd 144(%rsp), %xmm0   # E_L
    addsd 32(%rsp), %xmm0
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 136(%rsp), %xmm2   # SR
    mulsd %xmm2, %xmm0
    movsd %xmm0, 200(%rsp)   # SR*F_L[4]
    
    # Compute -SL*F_R and accumulate
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    movsd 168(%rsp), %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, 168(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 88(%rsp), %xmm0
    movsd 128(%rsp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    movsd 176(%rsp), %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, 176(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    movsd 184(%rsp), %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, 184(%rsp)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    movsd 192(%rsp), %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, 192(%rsp)
    
    movsd 152(%rsp), %xmm0   # E_R
    addsd 88(%rsp), %xmm0
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm2   # SL
    mulsd %xmm2, %xmm0
    movsd 200(%rsp), %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, 200(%rsp)
    
    # Add SR*SL*(U_R - U_L)
    movsd 136(%rsp), %xmm0   # SR
    movsd 128(%rsp), %xmm1   # SL
    mulsd %xmm1, %xmm0       # SR*SL
    
    # U_R[0] - U_L[0] = rho_R - rho_L
    movsd 56(%rsp), %xmm1    # rho_R
    movsd 0(%rsp), %xmm2     # rho_L
    subsd %xmm2, %xmm1       # rho_R - rho_L
    mulsd %xmm0, %xmm1
    movsd 168(%rsp), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, 168(%rsp)
    
    # U_R[1] - U_L[1] = rho_R*u_R - rho_L*u_L
    movsd 56(%rsp), %xmm1    # rho_R
    movsd 64(%rsp), %xmm2    # u_R
    mulsd %xmm2, %xmm1
    movsd 0(%rsp), %xmm2     # rho_L
    movsd 8(%rsp), %xmm3     # u_L
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 176(%rsp), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, 176(%rsp)
    
    # U_R[2] - U_L[2] = rho_R*v_R - rho_L*v_L
    movsd 56(%rsp), %xmm1    # rho_R
    movsd 72(%rsp), %xmm2    # v_R
    mulsd %xmm2, %xmm1
    movsd 0(%rsp), %xmm2     # rho_L
    movsd 16(%rsp), %xmm3    # v_L
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 184(%rsp), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, 184(%rsp)
    
    # U_R[3] - U_L[3] = rho_R*w_R - rho_L*w_L
    movsd 56(%rsp), %xmm1    # rho_R
    movsd 80(%rsp), %xmm2    # w_R
    mulsd %xmm2, %xmm1
    movsd 0(%rsp), %xmm2     # rho_L
    movsd 24(%rsp), %xmm3    # w_L
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 192(%rsp), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, 192(%rsp)
    
    # U_R[4] - U_L[4] = E_R - E_L
    movsd 152(%rsp), %xmm1   # E_R
    movsd 144(%rsp), %xmm2   # E_L
    subsd %xmm2, %xmm1       # E_R - E_L
    mulsd %xmm0, %xmm1
    movsd 200(%rsp), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, 200(%rsp)
    
    # Divide by denominator
    movsd 160(%rsp), %xmm0   # denominator
    movq $0, %rbx
    
.hlle_flux_loop:
    cmpq $5, %rbx
    jge .hlle_flux_done
    
    movsd 168(%rsp, %rbx, 8), %xmm1
    divsd %xmm0, %xmm1
    
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm1, (%r9, %rax, 1)
    
    addq $8, %rax
    incq %rbx
    jmp .hlle_flux_loop
    
.hlle_flux_done:
    addq $160, %rsp
    jmp .next_face
    
.hlle_use_fl:
    # F_L
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm0, (%r9, %rax)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %rax)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r9, %rax)
    
    movsd 0(%rsp), %xmm0     # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r9, %rax)
    
    movsd 144(%rsp), %xmm0   # E_L
    addsd 32(%rsp), %xmm0
    movsd 8(%rsp), %xmm1     # u_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax)
    
    addq $160, %rsp
    jmp .next_face
    
.hlle_use_fr:
    # F_R
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm0, (%r9, %rax)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %rax)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r9, %rax)
    
    movsd 56(%rsp), %xmm0    # rho_R
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r9, %rax)
    
    movsd 152(%rsp), %xmm0   # E_R
    addsd 88(%rsp), %xmm0
    movsd 64(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax)
    
    addq $160, %rsp
    jmp .next_face
    
.zero_flux:
    movq %r10, %rax
    imulq $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9, %rax)
    movsd %xmm0, 8(%r9, %rax)
    movsd %xmm0, 16(%r9, %rax)
    movsd %xmm0, 24(%r9, %rax)
    movsd %xmm0, 32(%r9, %rax)
    
.next_face:
    incq %r10
    jmp .face_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    leave
    retq

.section .rodata
.align 8
.half:
    .double 0.5
