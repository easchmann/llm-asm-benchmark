.section .text
.globl spark_riemann

spark_riemann:
    # Arguments: %rdi=n, %rsi=qm, %rdx=qp, %rcx=shock, %r8=hybrid, %xmm0=tiny, %r9=flux
    pushq %rbp
    movq %rsp, %rbp
    subq $400, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12            # n
    movq %rsi, %r13            # qm
    movq %rdx, %r14            # qp
    movq %rcx, %r15            # shock
    movq %r8, %rbx             # hybrid
    movsd %xmm0, 384(%rsp)     # tiny
    
    xorl %r10d, %r10d          # f = 0
    
.L_loop:
    cmpl %r12d, %r10d
    jg .L_end
    
    # Load L state: qp[7*(f+1) ... 7*(f+1)+6]
    movq %r10, %rax
    imulq $56, %rax            # 7*8 = 56
    movsd (%r14,%rax), %xmm1
    movsd %xmm1, (%rsp)        # rho_L
    movsd 8(%r14,%rax), %xmm1
    movsd %xmm1, 8(%rsp)       # u_L
    movsd 16(%r14,%rax), %xmm1
    movsd %xmm1, 16(%rsp)      # v_L
    movsd 24(%r14,%rax), %xmm1
    movsd %xmm1, 24(%rsp)      # w_L
    movsd 32(%r14,%rax), %xmm1
    movsd %xmm1, 32(%rsp)      # p_L
    movsd 40(%r14,%rax), %xmm1
    movsd %xmm1, 40(%rsp)      # gamma_L
    movsd 48(%r14,%rax), %xmm1
    movsd %xmm1, 48(%rsp)      # re_L
    
    # Load R state: qm[7*(f+2) ... 7*(f+2)+6]
    movq %r10, %rax
    addq $1, %rax
    imulq $56, %rax
    movsd (%r13,%rax), %xmm1
    movsd %xmm1, 56(%rsp)      # rho_R
    movsd 8(%r13,%rax), %xmm1
    movsd %xmm1, 64(%rsp)      # u_R
    movsd 16(%r13,%rax), %xmm1
    movsd %xmm1, 72(%rsp)      # v_R
    movsd 24(%r13,%rax), %xmm1
    movsd %xmm1, 80(%rsp)      # w_R
    movsd 32(%r13,%rax), %xmm1
    movsd %xmm1, 88(%rsp)      # p_R
    movsd 40(%r13,%rax), %xmm1
    movsd %xmm1, 96(%rsp)      # gamma_R
    movsd 48(%r13,%rax), %xmm1
    movsd %xmm1, 104(%rsp)     # re_R
    
    # Check bounds: if any of rho_L, rho_R, p_L, p_R in (0, tiny)
    xorpd %xmm0, %xmm0
    movsd 384(%rsp), %xmm15
    
    movsd (%rsp), %xmm2
    comisd %xmm0, %xmm2
    jbe .L_check_rho_R
    comisd %xmm2, %xmm15
    jae .L_check_rho_R
    jmp .L_skip
.L_check_rho_R:
    movsd 56(%rsp), %xmm2
    comisd %xmm0, %xmm2
    jbe .L_check_p_L
    comisd %xmm2, %xmm15
    jae .L_check_p_L
    jmp .L_skip
.L_check_p_L:
    movsd 32(%rsp), %xmm2
    comisd %xmm0, %xmm2
    jbe .L_check_p_R
    comisd %xmm2, %xmm15
    jae .L_check_p_R
    jmp .L_skip
.L_check_p_R:
    movsd 88(%rsp), %xmm2
    comisd %xmm0, %xmm2
    jbe .L_compute
    comisd %xmm2, %xmm15
    jae .L_compute
    jmp .L_skip
    
.L_compute:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 40(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    divsd (%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 112(%rsp)
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 96(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    divsd 56(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 120(%rsp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm1
    subsd 112(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    subsd 120(%rsp), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, 128(%rsp)
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm1
    addsd 112(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    addsd 120(%rsp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, 136(%rsp)
    
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd (%rsp), %xmm1
    mulsd .dconst(%rip), %xmm1
    addsd 48(%rsp), %xmm1
    movsd %xmm1, 144(%rsp)
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd 64(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 56(%rsp), %xmm1
    mulsd .dconst(%rip), %xmm1
    addsd 104(%rsp), %xmm1
    movsd %xmm1, 152(%rsp)
    
    # Check if hybrid and shock
    testq %rbx, %rbx
    jz .L_hllc
    movq %r10, %rax
    addq $1, %rax
    movq (%r15,%rax,8), %rcx
    testq %rcx, %rcx
    jnz .L_hlle
    movq %r10, %rax
    addq $2, %rax
    movq (%r15,%rax,8), %rcx
    testq %rcx, %rcx
    jz .L_hllc
    
.L_hlle:
    xorpd %xmm0, %xmm0
    movsd 128(%rsp), %xmm1
    comisd %xmm0, %xmm1
    ja .L_flux_L
    movsd 136(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .L_flux_R
    
    # HLLE flux: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # For now, simplify by using F_L
    jmp .L_flux_L
    
.L_hllc:
    xorpd %xmm0, %xmm0
    movsd 128(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_flux_L
    movsd 136(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .L_flux_R
    
    # Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    movsd 56(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd 64(%rsp), %xmm2
    mulsd %xmm2, %xmm1        # rho_R * (SR - u_R)
    movsd %xmm1, 160(%rsp)
    
    movsd (%rsp), %xmm3
    movsd 128(%rsp), %xmm4
    subsd 8(%rsp), %xmm4
    mulsd %xmm4, %xmm3        # rho_L * (SL - u_L)
    movsd %xmm3, 168(%rsp)
    
    movsd 160(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 168(%rsp), %xmm4
    mulsd 8(%rsp), %xmm4
    subsd %xmm4, %xmm2
    movsd 32(%rsp), %xmm4
    subsd 88(%rsp), %xmm4
    addsd %xmm4, %xmm2
    
    movsd 160(%rsp), %xmm1
    subsd 168(%rsp), %xmm1
    divsd %xmm1, %xmm2
    movsd %xmm2, 176(%rsp)    # qs
    
    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd 168(%rsp), %xmm1
    movsd 176(%rsp), %xmm2
    subsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 184(%rsp)    # ps
    
    # Choose K and S
    xorpd %xmm0, %xmm0
    movsd 176(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_hllc_k_l
    movsd 136(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_hllc_k_r
    jmp .L_flux_R
.L_hllc_k_l:
    movq $0, %r11             # K = L
    movsd 128(%rsp), %xmm7    # S = SL
    jmp .L_hllc_compute
.L_hllc_k_r:
    movq $1, %r11             # K = R
    movsd 136(%rsp), %xmm7    # S = SR
    
.L_hllc_compute:
    # d = S - qs
    movsd 176(%rsp), %xmm6
    movsd %xmm7, %xmm5
    subsd %xmm6, %xmm5        # d = S - qs
    
    cmpq $0, %r11
    je .L_hllc_left
    
    # K = R
    movsd 56(%rsp), %xmm1
    subsd 64(%rsp), %xmm1     # S - u_K
    movsd %xmm1, %xmm2
    mulsd 56(%rsp), %xmm2     # rho_K * (S - u_K)
    
    # Us[0] = rho_K*(S - u_K)/d
    movsd %xmm2, %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 192(%rsp)
    
    # Us[1] = rho_K*(S - u_K)*qs/d
    movsd %xmm2, %xmm3
    mulsd 176(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 200(%rsp)
    
    # Us[2] = rho_K*v_K*(S - u_K)/d
    movsd %xmm2, %xmm3
    mulsd 72(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 208(%rsp)
    
    # Us[3] = rho_K*w_K*(S - u_K)/d
    movsd %xmm2, %xmm3
    mulsd 80(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 216(%rsp)
    
    # Us[4] = E_K*(S - u_K)/d + (ps*qs - p_K*u_K)/d
    movsd 152(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm5, %xmm3
    movsd 184(%rsp), %xmm4
    mulsd 176(%rsp), %xmm4
    movsd 88(%rsp), %xmm8
    mulsd 64(%rsp), %xmm8
    subsd %xmm8, %xmm4
    divsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 224(%rsp)
    
    jmp .L_hllc_flux
    
.L_hllc_left:
    # K = L
    movsd 128(%rsp), %xmm1
    subsd 8(%rsp), %xmm1      # S - u_K
    movsd %xmm1, %xmm2
    mulsd (%rsp), %xmm2       # rho_K * (S - u_K)
    
    # Us[0]
    movsd %xmm2, %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 192(%rsp)
    
    # Us[1]
    movsd %xmm2, %xmm3
    mulsd 176(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 200(%rsp)
    
    # Us[2]
    movsd %xmm2, %xmm3
    mulsd 16(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 208(%rsp)
    
    # Us[3]
    movsd %xmm2, %xmm3
    mulsd 24(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 216(%rsp)
    
    # Us[4]
    movsd 144(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm5, %xmm3
    movsd 184(%rsp), %xmm4
    mulsd 176(%rsp), %xmm4
    movsd 32(%rsp), %xmm8
    mulsd 8(%rsp), %xmm8
    subsd %xmm8, %xmm4
    divsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 224(%rsp)
    
.L_hllc_flux:
    # Compute F_K and apply F = F_K + S*(Us - U_K)
    cmpq $0, %r11
    je .L_hllc_flux_left
    
    # K = R: F_R
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd %xmm1, 232(%rsp)    # F[0]
    
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)    # F[1]
    
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)    # F[2]
    
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)    # F[3]
    
    movsd 152(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)    # F[4]
    
    # F = F_R + SR*(Us - U_R)
    # U_R[0] = rho_R
    movsd 192(%rsp), %xmm1
    subsd 56(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 232(%rsp), %xmm1
    movsd %xmm1, 232(%rsp)
    
    # U_R[1] = rho_R*u_R
    movsd 200(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 240(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)
    
    # U_R[2] = rho_R*v_R
    movsd 208(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 248(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    # U_R[3] = rho_R*w_R
    movsd 216(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 80(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 256(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    # U_R[4] = E_R
    movsd 224(%rsp), %xmm1
    subsd 152(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 264(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    jmp .L_store
    
.L_hllc_flux_left:
    # K = L: F_L
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 232(%rsp)    # F[0]
    
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)    # F[1]
    
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)    # F[2]
    
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)    # F[3]
    
    movsd 144(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)    # F[4]
    
    # F = F_L + SL*(Us - U_L)
    # U_L[0] = rho_L
    movsd 192(%rsp), %xmm1
    subsd (%rsp), %xmm1
    mulsd 128(%rsp), %xmm1
    addsd 232(%rsp), %xmm1
    movsd %xmm1, 232(%rsp)
    
    # U_L[1] = rho_L*u_L
    movsd 200(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd 240(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)
    
    # U_L[2] = rho_L*v_L
    movsd 208(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd 248(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    # U_L[3] = rho_L*w_L
    movsd 216(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd 256(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    # U_L[4] = E_L
    movsd 224(%rsp), %xmm1
    subsd 144(%rsp), %xmm1
    mulsd 128(%rsp), %xmm1
    addsd 264(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    jmp .L_store
    
.L_flux_L:
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 232(%rsp)
    
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)
    
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 144(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    jmp .L_store
    
.L_flux_R:
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd %xmm1, 232(%rsp)
    
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)
    
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 152(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    jmp .L_store
    
.L_skip:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 232(%rsp)
    movsd %xmm0, 240(%rsp)
    movsd %xmm0, 248(%rsp)
    movsd %xmm0, 256(%rsp)
    movsd %xmm0, 264(%rsp)
    
.L_store:
    movq %r10, %rax
    imulq $40, %rax
    movsd 232(%rsp), %xmm1
    movsd %xmm1, (%r9,%rax)
    movsd 240(%rsp), %xmm1
    movsd %xmm1, 8(%r9,%rax)
    movsd 248(%rsp), %xmm1
    movsd %xmm1, 16(%r9,%rax)
    movsd 256(%rsp), %xmm1
    movsd %xmm1, 24(%r9,%rax)
    movsd 264(%rsp), %xmm1
    movsd %xmm1, 32(%r9,%rax)
    
    incl %r10d
    jmp .L_loop
    
.L_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $400, %rsp
    popq %rbp
    ret

.section .data
.dconst:
    .double 0.5
