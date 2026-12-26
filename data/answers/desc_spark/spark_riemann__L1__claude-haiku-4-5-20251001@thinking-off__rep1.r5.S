.globl spark_riemann
.text

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $544, %rsp          # Extra space for local variables
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # tiny is in xmm0
    movsd %xmm0, 0(%rsp)     # [0] = tiny
    
    xorq %r10, %r10          # f = 0
    
.face_loop:
    cmpq %rdi, %r10
    jg .done
    
    # Calculate offsets
    # L state is qp[7*f], R state is qm[7*(f+1)]
    movq %r10, %rax
    imulq $56, %rax          # 7*8 = 56
    
    movq %r10, %rbx
    addq $1, %rbx
    imulq $56, %rbx
    
    # Load L state from qp[7*f+v]
    movsd (%rdx, %rax, 1), %xmm1        # rho_L
    movsd 8(%rdx, %rax, 1), %xmm2       # u_L
    movsd 16(%rdx, %rax, 1), %xmm3      # v_L
    movsd 24(%rdx, %rax, 1), %xmm4      # w_L
    movsd 32(%rdx, %rax, 1), %xmm5      # p_L
    movsd 40(%rdx, %rax, 1), %xmm6      # gamma_L
    movsd 48(%rdx, %rax, 1), %xmm7      # re_L
    
    # Load R state from qm[7*(f+1)+v]
    movsd (%rsi, %rbx, 1), %xmm8        # rho_R
    movsd 8(%rsi, %rbx, 1), %xmm9       # u_R
    movsd 16(%rsi, %rbx, 1), %xmm10     # v_R
    movsd 24(%rsi, %rbx, 1), %xmm11     # w_R
    movsd 32(%rsi, %rbx, 1), %xmm12     # p_R
    movsd 40(%rsi, %rbx, 1), %xmm13     # gamma_R
    movsd 48(%rsi, %rbx, 1), %xmm14     # re_R
    
    # Check tiny condition
    movsd 0(%rsp), %xmm0     # tiny
    xorpd %xmm15, %xmm15     # zero
    
    # Check if any of rho_L, rho_R, p_L, p_R in (0, tiny)
    comisd %xmm0, %xmm1      # rho_L vs tiny
    jb .check_tiny_rho_l_low
    comisd %xmm15, %xmm1
    jbe .check_tiny_rho_l_ok
.check_tiny_rho_l_low:
    jmp .zero_flux
.check_tiny_rho_l_ok:
    
    comisd %xmm0, %xmm8      # rho_R vs tiny
    jb .check_tiny_rho_r_low
    comisd %xmm15, %xmm8
    jbe .check_tiny_rho_r_ok
.check_tiny_rho_r_low:
    jmp .zero_flux
.check_tiny_rho_r_ok:
    
    comisd %xmm0, %xmm5      # p_L vs tiny
    jb .check_tiny_p_l_low
    comisd %xmm15, %xmm5
    jbe .check_tiny_p_l_ok
.check_tiny_p_l_low:
    jmp .zero_flux
.check_tiny_p_l_ok:
    
    comisd %xmm0, %xmm12     # p_R vs tiny
    jb .check_tiny_p_r_low
    comisd %xmm15, %xmm12
    jbe .check_tiny_p_r_ok
.check_tiny_p_r_low:
    jmp .zero_flux
.check_tiny_p_r_ok:
    
    # Save state values to stack
    subq $272, %rsp          # Allocate local frame
    movsd %xmm1, 8(%rsp)     # rho_L
    movsd %xmm2, 16(%rsp)    # u_L
    movsd %xmm3, 24(%rsp)    # v_L
    movsd %xmm4, 32(%rsp)    # w_L
    movsd %xmm5, 40(%rsp)    # p_L
    movsd %xmm6, 48(%rsp)    # gamma_L
    movsd %xmm7, 56(%rsp)    # re_L
    movsd %xmm8, 64(%rsp)    # rho_R
    movsd %xmm9, 72(%rsp)    # u_R
    movsd %xmm10, 80(%rsp)   # v_R
    movsd %xmm11, 88(%rsp)   # w_R
    movsd %xmm12, 96(%rsp)   # p_R
    movsd %xmm13, 104(%rsp)  # gamma_R
    movsd %xmm14, 112(%rsp)  # re_R
    
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 48(%rsp), %xmm0    # gamma_L
    mulsd 40(%rsp), %xmm0    # gamma_L * p_L
    divsd 8(%rsp), %xmm0     # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)   # c_L
    
    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 104(%rsp), %xmm0   # gamma_R
    mulsd 96(%rsp), %xmm0    # gamma_R * p_R
    divsd 64(%rsp), %xmm0    # / rho_R
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 128(%rsp)   # c_R
    
    # Compute SL = min(u_L - c_L, u_R - c_R)
    movsd 16(%rsp), %xmm0    # u_L
    subsd 120(%rsp), %xmm0   # u_L - c_L
    movsd 72(%rsp), %xmm1    # u_R
    subsd 128(%rsp), %xmm1   # u_R - c_R
    comisd %xmm1, %xmm0
    jle .sl_use_left
    movsd %xmm1, %xmm0
.sl_use_left:
    movsd %xmm0, 136(%rsp)   # SL
    
    # Compute SR = max(u_L + c_L, u_R + c_R)
    movsd 16(%rsp), %xmm0    # u_L
    addsd 120(%rsp), %xmm0   # u_L + c_L
    movsd 72(%rsp), %xmm1    # u_R
    addsd 128(%rsp), %xmm1   # u_R + c_R
    comisd %xmm0, %xmm1
    jle .sr_use_left
    movsd %xmm1, %xmm0
.sr_use_left:
    movsd %xmm0, 144(%rsp)   # SR
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd 16(%rsp), %xmm0    # u_L
    mulsd %xmm0, %xmm0       # u_L^2
    movsd 24(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm1       # v_L^2
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm1       # w_L^2
    addsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd 8(%rsp), %xmm0     # 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2)
    addsd 56(%rsp), %xmm0    # + re_L
    movsd %xmm0, 152(%rsp)   # E_L
    
    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd 72(%rsp), %xmm0    # u_R
    mulsd %xmm0, %xmm0       # u_R^2
    movsd 80(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm1       # v_R^2
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm1       # w_R^2
    addsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd 64(%rsp), %xmm0    # 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2)
    addsd 112(%rsp), %xmm0   # + re_R
    movsd %xmm0, 160(%rsp)   # E_R
    
    # Determine which method to use (HLLE or HLLC)
    cmpq $0, %r8
    je .use_hllc
    
    # Check shock array
    movq %r10, %rax
    movq -8(%rcx, %rax, 8), %rbx   # shock[f]
    cmpq $0, %rbx
    jne .use_hlle
    
    movq (%rcx, %rax, 8), %rbx     # shock[f+1]
    cmpq $0, %rbx
    jne .use_hlle
    
.use_hllc:
    movsd 136(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hllc_sl_positive
    
    # SL < 0, check SR
    movsd 144(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jle .hllc_sr_negative
    
    # SL < 0 and SR >= 0, compute HLLC middle state
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    movsd 144(%rsp), %xmm0   # SR
    movsd 72(%rsp), %xmm1    # u_R
    subsd %xmm1, %xmm0       # SR - u_R
    
    movsd 136(%rsp), %xmm2   # SL
    movsd 16(%rsp), %xmm3    # u_L
    subsd %xmm3, %xmm2       # SL - u_L
    
    movsd 64(%rsp), %xmm4    # rho_R
    mulsd %xmm0, %xmm4       # rho_R * (SR - u_R)
    
    movsd 8(%rsp), %xmm5     # rho_L
    mulsd %xmm2, %xmm5       # rho_L * (SL - u_L)
    
    movsd %xmm5, 168(%rsp)   # save rho_L*(SL-u_L)
    
    movsd 40(%rsp), %xmm6    # p_L
    movsd 96(%rsp), %xmm7    # p_R
    subsd %xmm7, %xmm6       # p_L - p_R
    
    # numerator for qs
    movsd 72(%rsp), %xmm7    # u_R
    movsd %xmm4, %xmm8
    mulsd %xmm7, %xmm8       # rho_R*(SR-u_R)*u_R
    
    movsd 16(%rsp), %xmm7    # u_L
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9       # rho_L*(SL-u_L)*u_L
    
    subsd %xmm9, %xmm8       # rho_R*(SR-u_R)*u_R - rho_L*(SL-u_L)*u_L
    addsd %xmm6, %xmm8       # + (p_L - p_R)
    
    # denominator for qs
    subsd %xmm5, %xmm4       # rho_R*(SR-u_R) - rho_L*(SL-u_L)
    divsd %xmm4, %xmm8
    movsd %xmm8, 176(%rsp)   # qs
    
    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd 176(%rsp), %xmm0   # qs
    movsd 16(%rsp), %xmm1    # u_L
    subsd %xmm1, %xmm0       # qs - u_L
    movsd 168(%rsp), %xmm1   # rho_L*(SL-u_L)
    mulsd %xmm0, %xmm1
    addsd 40(%rsp), %xmm1    # + p_L
    movsd %xmm1, 184(%rsp)   # ps
    
    # Check sign of qs to determine which side
    movsd 176(%rsp), %xmm0   # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hllc_use_left_state
    
    # qs < 0, use right state
    movsd 144(%rsp), %xmm0   # SR
    movsd 176(%rsp), %xmm1   # qs
    subsd %xmm1, %xmm0       # d = SR - qs
    movsd %xmm0, 192(%rsp)   # d
    
    # Compute U_R*, F_R, and combine
    movsd 64(%rsp), %xmm0    # rho_R
    movsd 144(%rsp), %xmm1   # SR
    movsd 72(%rsp), %xmm2    # u_R
    subsd %xmm2, %xmm1       # SR - u_R
    divsd 192(%rsp), %xmm1   # (SR - u_R) / d
    mulsd %xmm0, %xmm1       # rho_R * (SR - u_R) / d = rho_*
    
    # Compute flux components
    # flux[0] = F_R[0] + SR * (U_R*[0] - U_R[0])
    movsd 64(%rsp), %xmm2    # rho_R
    movsd 72(%rsp), %xmm3    # u_R
    mulsd %xmm3, %xmm2       # F_R[0] = rho_R*u_R
    
    movsd %xmm1, 200(%rsp)   # save rho_*
    subsd %xmm2, %xmm1       # rho_* - rho_R
    mulsd 144(%rsp), %xmm1   # SR * (rho_* - rho_R)
    addsd %xmm2, %xmm1
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm1, (%r9, %rax)  # flux[0]
    
    # flux[1] = F_R[1] + SR * (U_R*[1] - U_R[1])
    movsd 64(%rsp), %xmm0    # rho_R
    movsd 72(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0       # rho_R*u_R*u_R
    addsd 96(%rsp), %xmm0    # + p_R = F_R[1]
    
    movsd 200(%rsp), %xmm1   # rho_*
    movsd 176(%rsp), %xmm2   # qs
    mulsd %xmm2, %xmm1       # rho_* * qs = U_R*[1]
    
    movsd 64(%rsp), %xmm2    # rho_R
    movsd 72(%rsp), %xmm3    # u_R
    mulsd %xmm3, %xmm2       # rho_R*u_R = U_R[1]
    
    subsd %xmm2, %xmm1       # U_R*[1] - U_R[1]
    mulsd 144(%rsp), %xmm1   # SR * ...
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%r9, %rax) # flux[1]
    
    # flux[2] = F_R[2] + SR * (U_R*[2] - U_R[2])
    movsd 64(%rsp), %xmm0    # rho_R
    movsd 72(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1    # v_R
    mulsd %xmm1, %xmm0       # F_R[2]
    
    movsd 200(%rsp), %xmm1   # rho_*
    movsd 80(%rsp), %xmm2    # v_R
    mulsd %xmm2, %xmm1       # U_R*[2]
    
    movsd 64(%rsp), %xmm2    # rho_R
    movsd 80(%rsp), %xmm3    # v_R
    mulsd %xmm3, %xmm2       # U_R[2]
    
    subsd %xmm2, %xmm1
    mulsd 144(%rsp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%r9, %rax) # flux[2]
    
    # flux[3] = F_R[3] + SR * (U_R*[3] - U_R[3])
    movsd 64(%rsp), %xmm0    # rho_R
    movsd 72(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1    # w_R
    mulsd %xmm1, %xmm0       # F_R[3]
    
    movsd 200(%rsp), %xmm1   # rho_*
    movsd 88(%rsp), %xmm2    # w_R
    mulsd %xmm2, %xmm1       # U_R*[3]
    
    movsd 64(%rsp), %xmm2    # rho_R
    movsd 88(%rsp), %xmm3    # w_R
    mulsd %xmm3, %xmm2       # U_R[3]
    
    subsd %xmm2, %xmm1
    mulsd 144(%rsp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%r9, %rax) # flux[3]
    
    # flux[4] = F_R[4] + SR * (U_R*[4] - U_R[4])
    movsd 160(%rsp), %xmm0   # E_R
    addsd 96(%rsp), %xmm0    # E_R + p_R
    movsd 72(%rsp), %xmm1    # u_R
    mulsd %xmm1, %xmm0       # F_R[4]
    
    movsd 200(%rsp), %xmm1   # rho_*
    movsd 176(%rsp), %xmm2   # qs
    mulsd %xmm2, %xmm1       # rho_* * qs
    movsd 184(%rsp), %xmm2   # ps
    addsd %xmm2, %xmm1       # + ps
    movsd 72(%rsp), %xmm2    # u_R
    movsd 96(%rsp), %xmm3    # p_R
    mulsd %xmm2, %xmm3       # p_R * u_R
    subsd %xmm3, %xmm1
    movsd 192(%rsp), %xmm2   # d
    divsd %xmm2, %xmm1       # / d = U_R*[4]
    
    movsd 160(%rsp), %xmm2   # E_R = U_R[4]
    subsd %xmm2, %xmm1
    mulsd 144(%rsp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9, %rax) # flux[4]
    
    jmp .hllc_done
    
.hllc_use_left_state:
    # qs >= 0, use left state
    movsd 136(%rsp), %xmm0   # SL
    movsd 176(%rsp), %xmm1   # qs
    subsd %xmm1, %xmm0       # d = SL - qs
    movsd %xmm0, 192(%rsp)   # d
    
    movsd 8(%rsp), %xmm0     # rho_L
    movsd 136(%rsp), %xmm1   # SL
    movsd 16(%rsp), %xmm2    # u_L
    subsd %xmm2, %xmm1       # SL - u_L
    divsd 192(%rsp), %xmm1   # (SL - u_L) / d
    mulsd %xmm0, %xmm1       # rho_L * (SL - u_L) / d = rho_*
    movsd %xmm1, 200(%rsp)   # save rho_*
    
    # Compute flux components
    # flux[0] = F_L[0] + SL * (U_L*[0] - U_L[0])
    movsd 8(%rsp), %xmm2     # rho_L
    movsd 16(%rsp), %xmm3    # u_L
    mulsd %xmm3, %xmm2       # F_L[0] = rho_L*u_L
    
    subsd %xmm2, %xmm1       # rho_* - rho_L
    mulsd 136(%rsp), %xmm1   # SL * (rho_* - rho_L)
    addsd %xmm2, %xmm1
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm1, (%r9, %rax)  # flux[0]
    
    # flux[1] = F_L[1] + SL * (U_L*[1] - U_L[1])
    movsd 8(%rsp), %xmm0     # rho_L
    movsd 16(%rsp), %xmm1    # u_L
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0       # rho_L*u_L*u_L
    addsd 40(%rsp), %xmm0    # + p_L = F_L[1]
    
    movsd 200(%rsp), %xmm1   # rho_*
    movsd 176(%rsp), %xmm2   # qs
    mulsd %xmm2, %xmm1       # rho_* * qs = U_L*[1]
    
    movsd 8(%rsp), %xmm2     # rho_L
    movsd 16(%rsp), %xmm3    # u_L
    mulsd %xmm3, %xmm2       # rho_L*u_L = U_L[1]
    
    subsd %xmm2, %xmm1       # U_L*[1] - U_L[1]
    mulsd 136(%rsp), %xmm1   # SL * ...
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%r9, %rax) # flux[1]
    
    # flux[2] = F_L[2] + SL * (U_L*[2] - U_L[2])
    movsd 8(%rsp), %xmm0     # rho_L
    movsd 16(%rsp), %xmm1    # u_L
    mulsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1    # v_L
    mulsd %xmm1, %xmm0       # F_L[2]
    
    movsd 200(%rsp), %xmm1   # rho_*
    movsd 24(%rsp), %xmm2    # v_L
    mulsd %xmm2, %xmm1       # U_L*[2]
    
    movsd 8(%rsp), %xmm2     # rho_L
    movsd 24(%rsp), %xmm3    # v_L
    mulsd %xmm3, %xmm2       # U_L[2]
    
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%r9, %rax) # flux[2]
    
    # flux[3] = F_L[3] + SL * (U_L*[3] - U_L[3])
    movsd 8(%rsp), %xmm0     # rho_L
    movsd 16(%rsp), %xmm1    # u_L
    mulsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1    # w_L
    mulsd %xmm1, %xmm0       # F_L[3]
    
    movsd 200(%rsp), %xmm1   # rho_*
    movsd 32(%rsp), %xmm2    # w_L
    mulsd %xmm2, %xmm1       # U_L*[3]
    
    movsd 8(%rsp), %xmm2     # rho_L
    movsd 32(%rsp), %xmm3    # w_L
    mulsd %xmm3, %xmm2       # U_L[3]
    
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%r9, %rax) # flux[3]
    
    # flux[4] = F_L[4] + SL * (U_L*[4] - U_L[4])
    movsd 152(%rsp), %xmm0   # E_L
    addsd 40(%rsp), %xmm0    # E_L + p_L
    movsd 16(%rsp), %xmm1    # u_L
    mulsd %xmm1, %xmm0       # F_L[4]
    
    movsd 200(%rsp), %xmm1   # rho_*
    movsd 176(%rsp), %xmm2   # qs
    mulsd %xmm2, %xmm1       # rho_* * qs
    movsd 184(%rsp), %xmm2   # ps
    addsd %xmm2, %xmm1       # + ps
    movsd 16(%rsp), %xmm2    # u_L
    movsd 40(%rsp), %xmm3    # p_L
    mulsd %xmm2, %xmm3       # p_L * u_L
    subsd %xmm3, %xmm1
    movsd 192(%rsp), %xmm2   # d
    divsd %xmm2, %xmm1       # / d = U_L*[4]
    
    movsd 152(%rsp), %xmm2   # E_L = U_L[4]
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9, %rax) # flux[4]
    
    jmp .hllc_done
    
.hllc_sl_positive:
    # SL >= 0, use F_L
    movq %r10, %rax
    imulq $40, %rax
    
    movsd 8(%rsp), %xmm0     # rho_L
    movsd 16(%rsp), %xmm1    # u_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rax)  # flux[0]
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %rax)
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r9, %rax)
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r9, %rax)
    
    movsd 152(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax)
    
    jmp .hllc_done
    
.hllc_sr_negative:
    # SR < 0, use F_R
    movq %r10, %rax
    imulq $40, %rax
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rax)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %rax)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r9, %rax)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r9, %rax)
    
    movsd 160(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax)
    
    jmp .hllc_done
    
.hllc_done:
    addq $272, %rsp
    jmp .next_face
    
.use_hlle:
    # HLLE method
    movsd 136(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .hlle_not_sl_positive
    
    # SL > 0, use F_L
    jmp .hlle_use_fl
    
.hlle_not_sl_positive:
    movsd 144(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jge .hlle_middle
    
    # SR < 0, use F_R
    jmp .hlle_use_fr
    
.hlle_middle:
    # HLLE: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd 144(%rsp), %xmm0   # SR
    movsd 136(%rsp), %xmm1   # SL
    subsd %xmm1, %xmm0       # SR - SL
    movsd %xmm0, 168(%rsp)   # denominator
    
    movq $0, %rbx            # component index
    
.hlle_component_loop:
    cmpq $5, %rbx
    jge .hlle_done
    
    # Compute F_L[rbx]
    cmpq $0, %rbx
    je .hlle_comp_0_l
    cmpq $1, %rbx
    je .hlle_comp_1_l
    cmpq $2, %rbx
    je .hlle_comp_2_l
    cmpq $3, %rbx
    je .hlle_comp_3_l
    # rbx == 4
    movsd 152(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    jmp .hlle_have_fl
.hlle_comp_0_l:
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    jmp .hlle_have_fl
.hlle_comp_1_l:
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    jmp .hlle_have_fl
.hlle_comp_2_l:
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    jmp .hlle_have_fl
.hlle_comp_3_l:
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
.hlle_have_fl:
    movsd %xmm0, 176(%rsp)   # save F_L
    movsd 144(%rsp), %xmm0   # SR
    mulsd 176(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)   # SR * F_L
    
    # Compute F_R[rbx]
    cmpq $0, %rbx
    je .hlle_comp_0_r
    cmpq $1, %rbx
    je .hlle_comp_1_r
    cmpq $2, %rbx
    je .hlle_comp_2_r
    cmpq $3, %rbx
    je .hlle_comp_3_r
    # rbx == 4
    movsd 160(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    jmp .hlle_have_fr
.hlle_comp_0_r:
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    jmp .hlle_have_fr
.hlle_comp_1_r:
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 96(%rsp), %xmm0
    jmp .hlle_have_fr
.hlle_comp_2_r:
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    jmp .hlle_have_fr
.hlle_comp_3_r:
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
.hlle_have_fr:
    movsd %xmm0, 184(%rsp)   # save F_R
    movsd 136(%rsp), %xmm0   # SL
    mulsd 184(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    subsd %xmm0, %xmm1       # SR*F_L - SL*F_R
    
    # Add SR*SL*(U_R[rbx] - U_L[rbx])
    movsd 144(%rsp), %xmm0   # SR
    movsd 136(%rsp), %xmm2   # SL
    mulsd %xmm2, %xmm0       # SR*SL
    
    cmpq $0, %rbx
    je .hlle_u_comp_0
    cmpq $1, %rbx
    je .hlle_u_comp_1
    cmpq $2, %rbx
    je .hlle_u_comp_2
    cmpq $3, %rbx
    je .hlle_u_comp_3
    # rbx == 4
    movsd 160(%rsp), %xmm2
    movsd 152(%rsp), %xmm3
    subsd %xmm3, %xmm2
    jmp .hlle_have_u_diff
.hlle_u_comp_0:
    movsd 64(%rsp), %xmm2
    movsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    jmp .hlle_have_u_diff
.hlle_u_comp_1:
    movsd 64(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 8(%rsp), %xmm3
    movsd 16(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    jmp .hlle_have_u_diff
.hlle_u_comp_2:
    movsd 64(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 8(%rsp), %xmm3
    movsd 24(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    jmp .hlle_have_u_diff
.hlle_u_comp_3:
    movsd 64(%rsp), %xmm2
    movsd 88(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 8(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
.hlle_have_u_diff:
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    divsd 168(%rsp), %xmm1
    
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r13    # Base address for this face's flux
    movq %rbx, %r12
    imulq $8, %r12
    movsd %xmm1, (%r13, %r12) # flux[f*5 + rbx] = xmm1
    
    incq %rbx
    jmp .hlle_component_loop
    
.hlle_done:
    addq $272, %rsp
    jmp .next_face
    
.hlle_use_fl:
    movq %r10, %rax
    imulq $40, %rax
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rax)
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %rax)
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r9, %rax)
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r9, %rax)
    
    movsd 152(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax)
    
    addq $272, %rsp
    jmp .next_face
    
.hlle_use_fr:
    movq %r10, %rax
    imulq $40, %rax
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rax)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %rax)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r9, %rax)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r9, %rax)
    
    movsd 160(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax)
    
    addq $272, %rsp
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
