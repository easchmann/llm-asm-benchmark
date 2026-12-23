.section .text
.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $400, %rsp
    
    movq %rdi, %r12            # n
    movq %rsi, %r13            # qm
    movq %rdx, %r14            # qp
    movq %rcx, %r15            # shock
    movq %r8, %rbx             # hybrid
    movsd %xmm0, (%rsp)        # tiny at offset 0
    
    xorl %r10d, %r10d          # f = 0
    
.L_loop:
    cmpl %r12d, %r10d
    jg .L_end
    
    # Load L state: qp[7*f+v] (right face of cell f-1)
    movq %r10, %rax
    imulq $56, %rax            # 7*8
    movsd (%r14,%rax), %xmm1
    movsd %xmm1, 8(%rsp)       # rho_L
    movsd 8(%r14,%rax), %xmm1
    movsd %xmm1, 16(%rsp)      # u_L
    movsd 16(%r14,%rax), %xmm1
    movsd %xmm1, 24(%rsp)      # v_L
    movsd 24(%r14,%rax), %xmm1
    movsd %xmm1, 32(%rsp)      # w_L
    movsd 32(%r14,%rax), %xmm1
    movsd %xmm1, 40(%rsp)      # p_L
    movsd 40(%r14,%rax), %xmm1
    movsd %xmm1, 48(%rsp)      # gamma_L
    movsd 48(%r14,%rax), %xmm1
    movsd %xmm1, 56(%rsp)      # re_L
    
    # Load R state: qm[7*(f+1)+v] (left face of cell f)
    movq %r10, %rax
    addq $1, %rax
    imulq $56, %rax
    movsd (%r13,%rax), %xmm1
    movsd %xmm1, 64(%rsp)      # rho_R
    movsd 8(%r13,%rax), %xmm1
    movsd %xmm1, 72(%rsp)      # u_R
    movsd 16(%r13,%rax), %xmm1
    movsd %xmm1, 80(%rsp)      # v_R
    movsd 24(%r13,%rax), %xmm1
    movsd %xmm1, 88(%rsp)      # w_R
    movsd 32(%r13,%rax), %xmm1
    movsd %xmm1, 96(%rsp)      # p_R
    movsd 40(%r13,%rax), %xmm1
    movsd %xmm1, 104(%rsp)     # gamma_R
    movsd 48(%r13,%rax), %xmm1
    movsd %xmm1, 112(%rsp)     # re_R
    
    # Check tiny bounds
    movsd (%rsp), %xmm15       # tiny
    xorpd %xmm0, %xmm0
    
    # Check rho_L
    movsd 8(%rsp), %xmm1       # rho_L
    comisd %xmm0, %xmm1
    jbe .L_check_rho_R_tiny
    comisd %xmm15, %xmm1
    jb .L_skip
    
.L_check_rho_R_tiny:
    movsd 64(%rsp), %xmm1      # rho_R
    comisd %xmm0, %xmm1
    jbe .L_check_p_L_tiny
    comisd %xmm15, %xmm1
    jb .L_skip
    
.L_check_p_L_tiny:
    movsd 40(%rsp), %xmm1      # p_L
    comisd %xmm0, %xmm1
    jbe .L_check_p_R_tiny
    comisd %xmm15, %xmm1
    jb .L_skip
    
.L_check_p_R_tiny:
    movsd 96(%rsp), %xmm1      # p_R
    comisd %xmm0, %xmm1
    jbe .L_compute
    comisd %xmm15, %xmm1
    jb .L_skip
    
.L_compute:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 48(%rsp), %xmm1
    mulsd 40(%rsp), %xmm1
    divsd 8(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 120(%rsp)
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 104(%rsp), %xmm1
    mulsd 96(%rsp), %xmm1
    divsd 64(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 128(%rsp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 16(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    subsd 128(%rsp), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, 136(%rsp)
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 16(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    addsd 128(%rsp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, 144(%rsp)
    
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd .dconst(%rip), %xmm1
    addsd 56(%rsp), %xmm1
    movsd %xmm1, 152(%rsp)
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 88(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd .dconst(%rip), %xmm1
    addsd 112(%rsp), %xmm1
    movsd %xmm1, 160(%rsp)
    
    # Check if hybrid and shock
    testq %rbx, %rbx
    jz .L_hllc
    movq %r10, %rax
    movq (%r15,%rax,8), %rcx   # shock[f] for cell f-1
    testq %rcx, %rcx
    jnz .L_hlle
    movq %r10, %rax
    addq $1, %rax
    movq (%r15,%rax,8), %rcx   # shock[f+1] for cell f
    testq %rcx, %rcx
    jz .L_hllc
    
.L_hlle:
    xorpd %xmm0, %xmm0
    movsd 136(%rsp), %xmm1
    comisd %xmm0, %xmm1
    ja .L_flux_L
    movsd 144(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .L_flux_R
    
    # HLLE: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # Compute F_L
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 168(%rsp)     # F_L[0]
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    addsd 40(%rsp), %xmm1
    movsd %xmm1, 176(%rsp)     # F_L[1]
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 184(%rsp)     # F_L[2]
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    movsd %xmm1, 192(%rsp)     # F_L[3]
    
    movsd 152(%rsp), %xmm1
    addsd 40(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 200(%rsp)     # F_L[4]
    
    # Compute F_R
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 208(%rsp)     # F_R[0]
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    movsd %xmm1, 216(%rsp)     # F_R[1]
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 224(%rsp)     # F_R[2]
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    movsd %xmm1, 232(%rsp)     # F_R[3]
    
    movsd 160(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)     # F_R[4]
    
    # SR - SL
    movsd 144(%rsp), %xmm0
    subsd 136(%rsp), %xmm0
    
    movsd 144(%rsp), %xmm1
    mulsd 168(%rsp), %xmm1     # SR * F_L[0]
    movsd 136(%rsp), %xmm2
    mulsd 208(%rsp), %xmm2     # SL * F_R[0]
    subsd %xmm2, %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 144(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2      # SL*SR*rho_R
    movsd 136(%rsp), %xmm3
    mulsd 144(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3       # SL*SR*rho_L
    subsd %xmm3, %xmm2         # SL*SR*(rho_R - rho_L)
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 144(%rsp), %xmm1
    mulsd 176(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 216(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 144(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    mulsd 64(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd 136(%rsp), %xmm2
    mulsd 144(%rsp), %xmm2
    movsd 16(%rsp), %xmm4
    mulsd 8(%rsp), %xmm4
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 144(%rsp), %xmm1
    mulsd 184(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 224(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 144(%rsp), %xmm2
    mulsd 80(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 136(%rsp), %xmm3
    mulsd 144(%rsp), %xmm3
    mulsd 24(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 264(%rsp)
    
    movsd 144(%rsp), %xmm1
    mulsd 192(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 232(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 144(%rsp), %xmm2
    mulsd 88(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 136(%rsp), %xmm3
    mulsd 144(%rsp), %xmm3
    mulsd 32(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 272(%rsp)
    
    movsd 144(%rsp), %xmm1
    mulsd 200(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 240(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 136(%rsp), %xmm2
    mulsd 144(%rsp), %xmm2
    mulsd 160(%rsp), %xmm2
    movsd 136(%rsp), %xmm3
    mulsd 144(%rsp), %xmm3
    mulsd 152(%rsp), %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 280(%rsp)
    
    jmp .L_store
    
.L_hllc:
    xorpd %xmm0, %xmm0
    movsd 136(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_flux_L
    
    movsd 144(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .L_flux_R
    
    # qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    movsd 64(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 168(%rsp)
    
    movsd 8(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 176(%rsp)
    
    movsd 168(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd 176(%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 40(%rsp), %xmm2
    subsd 96(%rsp), %xmm2
    addsd %xmm2, %xmm1
    
    movsd 168(%rsp), %xmm2
    subsd 176(%rsp), %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, 184(%rsp)
    
    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd 176(%rsp), %xmm1
    movsd 184(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd 40(%rsp), %xmm1
    movsd %xmm1, 192(%rsp)
    
    xorpd %xmm0, %xmm0
    movsd 184(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_hllc_k_l
    
    movsd 144(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .L_flux_R
    
    movq $1, %r11
    movsd 144(%rsp), %xmm7
    jmp .L_hllc_compute
    
.L_hllc_k_l:
    movq $0, %r11
    movsd 136(%rsp), %xmm7
    
.L_hllc_compute:
    movsd 184(%rsp), %xmm6
    movsd %xmm7, %xmm5
    subsd %xmm6, %xmm5
    
    cmpq $0, %r11
    je .L_hllc_left
    
    # K = R case
    movsd %xmm7, %xmm1
    subsd 72(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd 64(%rsp), %xmm2
    
    movsd %xmm2, %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 200(%rsp)
    
    movsd %xmm2, %xmm3
    mulsd 184(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 208(%rsp)
    
    movsd %xmm2, %xmm3
    mulsd 80(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 216(%rsp)
    
    movsd %xmm2, %xmm3
    mulsd 88(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 224(%rsp)
    
    movsd 160(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm5, %xmm3
    movsd 192(%rsp), %xmm4
    mulsd 184(%rsp), %xmm4
    movsd 96(%rsp), %xmm8
    mulsd 72(%rsp), %xmm8
    subsd %xmm8, %xmm4
    divsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 232(%rsp)
    
    jmp .L_hllc_flux
    
.L_hllc_left:
    movsd %xmm7, %xmm1
    subsd 16(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd 8(%rsp), %xmm2
    
    movsd %xmm2, %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 200(%rsp)
    
    movsd %xmm2, %xmm3
    mulsd 184(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 208(%rsp)
    
    movsd %xmm2, %xmm3
    mulsd 24(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 216(%rsp)
    
    movsd %xmm2, %xmm3
    mulsd 32(%rsp), %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 224(%rsp)
    
    movsd 152(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm5, %xmm3
    movsd 192(%rsp), %xmm4
    mulsd 184(%rsp), %xmm4
    movsd 40(%rsp), %xmm8
    mulsd 16(%rsp), %xmm8
    subsd %xmm8, %xmm4
    divsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 232(%rsp)
    
.L_hllc_flux:
    cmpq $0, %r11
    je .L_hllc_flux_left
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)
    
    movsd 160(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)
    
    movsd 200(%rsp), %xmm1
    subsd 64(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    addsd 248(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 208(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 144(%rsp), %xmm1
    addsd 256(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 216(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    mulsd 80(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 144(%rsp), %xmm1
    addsd 264(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    movsd 224(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    mulsd 88(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 144(%rsp), %xmm1
    addsd 272(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)
    
    movsd 232(%rsp), %xmm1
    subsd 160(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    addsd 280(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)
    
    jmp .L_store
    
.L_hllc_flux_left:
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    addsd 40(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)
    
    movsd 152(%rsp), %xmm1
    addsd 40(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)
    
    movsd 200(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 248(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 208(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 256(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 216(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 264(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    movsd 224(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    mulsd 32(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 272(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)
    
    movsd 232(%rsp), %xmm1
    subsd 152(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    addsd 280(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)
    
    jmp .L_store
    
.L_flux_L:
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    addsd 40(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)
    
    movsd 152(%rsp), %xmm1
    addsd 40(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)
    
    jmp .L_store
    
.L_flux_R:
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    
    movsd 64(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)
    
    movsd 160(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)
    
    jmp .L_store
    
.L_skip:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 248(%rsp)
    movsd %xmm0, 256(%rsp)
    movsd %xmm0, 264(%rsp)
    movsd %xmm0, 272(%rsp)
    movsd %xmm0, 280(%rsp)
    
.L_store:
    movq %r10, %rax
    imulq $40, %rax
    movsd 248(%rsp), %xmm0
    movsd %xmm0, (%r9,%rax)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 8(%r9,%rax)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 16(%r9,%rax)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 24(%r9,%rax)
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 32(%r9,%rax)
    
    incl %r10d
    jmp .L_loop
    
.L_end:
    addq $400, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.dconst:
    .double 0.5
