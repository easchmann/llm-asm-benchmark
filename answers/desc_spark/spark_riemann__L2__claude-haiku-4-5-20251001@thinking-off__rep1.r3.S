/* x86-64 HLLC Riemann Solver Implementation */
.globl spark_riemann
.text

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    /* Save arguments */
    mov %rdi, %r12              /* r12 = n */
    mov %rsi, %r13              /* r13 = qm */
    mov %rdx, %r14              /* r14 = qp */
    mov %rcx, %r15              /* r15 = shock */
    mov %r8, %rbx               /* rbx = hybrid */
    movsd %xmm0, -8(%rbp)       /* [rbp-8] = tiny */
    mov 16(%rbp), %r9           /* r9 = flux (7th arg on stack) */
    mov %r9, -16(%rbp)          /* [rbp-16] = flux */
    
    xor %r10, %r10              /* r10 = face counter f */
    
.loop_faces:
    cmp %r12, %r10
    jge .done
    
    /* Cell indices: Left state L: qp[7*(f+1)], Right state R: qm[7*(f+1)] */
    lea 1(%r10), %rax
    imul $56, %rax              /* 7*8 = 56 bytes per cell */
    mov %rax, %rsi
    add %r14, %rsi              /* rsi = &qp[7*(f+1)] */
    
    lea 1(%r10), %rax
    imul $56, %rax
    mov %rax, %rdi
    add %r13, %rdi              /* rdi = &qm[7*(f+1)] */
    
    /* Load left state */
    movsd 0(%rsi), %xmm1        /* rho_L */
    movsd 8(%rsi), %xmm2        /* u_L */
    movsd 16(%rsi), %xmm3       /* v_L */
    movsd 24(%rsi), %xmm4       /* w_L */
    movsd 32(%rsi), %xmm5       /* p_L */
    movsd 40(%rsi), %xmm6       /* gamma_L */
    movsd 48(%rsi), %xmm7       /* eps_L */
    
    /* Load right state */
    movsd 0(%rdi), %xmm8        /* rho_R */
    movsd 8(%rdi), %xmm9        /* u_R */
    movsd 16(%rdi), %xmm10      /* v_R */
    movsd 24(%rdi), %xmm11      /* w_R */
    movsd 32(%rdi), %xmm12      /* p_R */
    movsd 40(%rdi), %xmm13      /* gamma_R */
    movsd 48(%rdi), %xmm14      /* eps_R */
    
    /* Load tiny */
    movsd -8(%rbp), %xmm0       /* tau */
    
    /* Check tiny conditions */
    xorpd %xmm15, %xmm15
    
    /* Check rho_L > 0 and >= tau */
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm0
    ja .zero_flux
    
    /* Check p_L > 0 and >= tau */
    comisd %xmm15, %xmm5
    jbe .zero_flux
    comisd %xmm5, %xmm0
    ja .zero_flux
    
    /* Check rho_R > 0 and >= tau */
    comisd %xmm15, %xmm8
    jbe .zero_flux
    comisd %xmm8, %xmm0
    ja .zero_flux
    
    /* Check p_R > 0 and >= tau */
    comisd %xmm15, %xmm12
    jbe .zero_flux
    comisd %xmm12, %xmm0
    ja .zero_flux
    
    /* All checks passed */
    
    /* Compute sound speeds: c_s = sqrt(gamma_s * p_s / rho_s) */
    
    /* c_L */
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -24(%rsp)      /* save c_L */
    
    /* c_R */
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -32(%rsp)      /* save c_R */
    
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd -24(%rsp), %xmm0
    movsd %xmm2, %xmm15
    subsd %xmm0, %xmm15         /* u_L - c_L */
    
    movsd -32(%rsp), %xmm0
    movsd %xmm9, %xmm14
    subsd %xmm0, %xmm14         /* u_R - c_R */
    
    comisd %xmm14, %xmm15
    jle .sl_is_left
    movsd %xmm14, %xmm15
.sl_is_left:
    movsd %xmm15, -40(%rsp)     /* save S_L */
    
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd -24(%rsp), %xmm0
    movsd %xmm2, %xmm15
    addsd %xmm0, %xmm15         /* u_L + c_L */
    
    movsd -32(%rsp), %xmm0
    movsd %xmm9, %xmm14
    addsd %xmm0, %xmm14         /* u_R + c_R */
    
    comisd %xmm14, %xmm15
    jge .sr_is_left
    movsd %xmm14, %xmm15
.sr_is_left:
    movsd %xmm15, -48(%rsp)     /* save S_R */
    
    /* Check if using HLLE */
    test %rbx, %rbx
    jz .use_hllc
    
    /* Check shock flags: shock[f+1] and shock[f+2] */
    lea 1(%r10), %rax
    mov (%r15, %rax, 8), %rcx
    lea 2(%r10), %rax
    mov (%r15, %rax, 8), %rdx
    or %rdx, %rcx
    test %rcx, %rcx
    jz .use_hllc
    
    jmp .use_hlle
    
.use_hllc:
    /* Compute E_s = 0.5 * rho_s * |u_s|^2 + eps_s */
    
    /* E_L */
    movsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0          /* u_L^2 */
    movsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14        /* v_L^2 */
    addsd %xmm14, %xmm0
    movsd %xmm4, %xmm14
    mulsd %xmm14, %xmm14        /* w_L^2 */
    addsd %xmm14, %xmm0         /* |u_L|^2 */
    
    mulsd %xmm1, %xmm0          /* rho_L * |u_L|^2 */
    
    movsd %xmm0, %xmm14
    addsd %xmm14, %xmm14        /* 2 * rho_L * |u_L|^2 */
    divsd %xmm14, %xmm0         /* divide by 2 */
    addsd %xmm7, %xmm0          /* E_L */
    movsd %xmm0, -56(%rsp)
    
    /* E_R */
    movsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm0
    mulsd %xmm8, %xmm0
    
    movsd %xmm0, %xmm14
    addsd %xmm14, %xmm14
    divsd %xmm14, %xmm0
    addsd %xmm14, %xmm0         /* E_R */
    movsd %xmm0, -64(%rsp)
    
    /* Compute q* numerator and denominator */
    movsd -40(%rsp), %xmm0      /* S_L */
    subsd %xmm2, %xmm0          /* N_L = S_L - u_L */
    movsd %xmm0, -72(%rsp)
    
    movsd -48(%rsp), %xmm0      /* S_R */
    subsd %xmm9, %xmm0          /* N_R = S_R - u_R */
    movsd %xmm0, -80(%rsp)
    
    /* q* numerator: rho_R u_R N_R - rho_L u_L N_L + p_L - p_R */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd -80(%rsp), %xmm0
    
    movsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    mulsd -72(%rsp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd %xmm5, %xmm14
    subsd %xmm12, %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, -88(%rsp)
    
    /* q* denominator: rho_R N_R - rho_L N_L */
    movsd %xmm8, %xmm0
    mulsd -80(%rsp), %xmm0
    
    movsd %xmm1, %xmm14
    mulsd -72(%rsp), %xmm14
    subsd %xmm14, %xmm0
    movsd %xmm0, -96(%rsp)
    
    /* q* */
    movsd -88(%rsp), %xmm0
    divsd -96(%rsp), %xmm0
    movsd %xmm0, -104(%rsp)
    
    /* Compute F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L) */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -112(%rsp)     /* rho_L u_L for F_L[0] */
    
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm5, %xmm14         /* F_L[1] */
    movsd %xmm14, -120(%rsp)
    
    movsd -112(%rsp), %xmm14
    mulsd %xmm3, %xmm14         /* F_L[2] */
    movsd %xmm14, -128(%rsp)
    
    movsd -112(%rsp), %xmm14
    mulsd %xmm4, %xmm14         /* F_L[3] */
    movsd %xmm14, -136(%rsp)
    
    movsd -56(%rsp), %xmm14
    addsd %xmm5, %xmm14
    mulsd %xmm2, %xmm14         /* F_L[4] */
    movsd %xmm14, -144(%rsp)
    
    /* Compute F_R = (rho_R u_R, rho_R u_R^2 + p_R, rho_R u_R v_R, rho_R u_R w_R, (E_R + p_R) u_R) */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, -152(%rsp)     /* rho_R u_R for F_R[0] */
    
    movsd %xmm0, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm12, %xmm14        /* F_R[1] */
    movsd %xmm14, -160(%rsp)
    
    movsd -152(%rsp), %xmm14
    mulsd %xmm10, %xmm14        /* F_R[2] */
    movsd %xmm14, -168(%rsp)
    
    movsd -152(%rsp), %xmm14
    mulsd %xmm11, %xmm14        /* F_R[3] */
    movsd %xmm14, -176(%rsp)
    
    movsd -64(%rsp), %xmm14
    addsd %xmm12, %xmm14
    mulsd %xmm9, %xmm14         /* F_R[4] */
    movsd %xmm14, -184(%rsp)
    
    /* Determine HLLC flux region */
    movsd -40(%rsp), %xmm0      /* S_L */
    xorpd %xmm15, %xmm15
    
    comisd %xmm15, %xmm0
    jg .hllc_region1            /* S_L > 0 */
    
    movsd -104(%rsp), %xmm14    /* q* */
    comisd %xmm15, %xmm14
    jge .hllc_region2           /* q* >= 0 */
    
    movsd -48(%rsp), %xmm0      /* S_R */
    comisd %xmm15, %xmm0
    jge .hllc_region3           /* S_R >= 0 */
    
    jmp .hllc_region4           /* Otherwise */
    
.hllc_region1:
    /* Use F_L */
    mov -16(%rbp), %rax
    imul $40, %r10, %rcx
    movsd -112(%rsp), %xmm0
    movsd %xmm0, 0(%rax, %rcx)
    movsd -120(%rsp), %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    movsd -128(%rsp), %xmm0
    movsd %xmm0, 16(%rax, %rcx)
    movsd -136(%rsp), %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    movsd -144(%rsp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.hllc_region2:
    /* Use F_L + S_L(U*_L - U_L) */
    /* D_L = S_L - q* */
    movsd -40(%rsp), %xmm0
    subsd -104(%rsp), %xmm0
    movsd %xmm0, -192(%rsp)
    
    /* p* = rho_L N_L (q* - u_L) + p_L */
    movsd %xmm1, %xmm14
    mulsd -72(%rsp), %xmm14
    movsd -104(%rsp), %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm5, %xmm14
    movsd %xmm14, -200(%rsp)    /* p* */
    
    /* U*_L[0] = rho_L N_L / D_L */
    movsd %xmm1, %xmm14
    mulsd -72(%rsp), %xmm14
    divsd -192(%rsp), %xmm14
    
    /* U*_L[1] = U*_L[0] * q* */
    movsd %xmm14, %xmm15
    mulsd -104(%rsp), %xmm15
    
    /* U*_L[2] = rho_L v_L N_L / D_L */
    movsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    mulsd -72(%rsp), %xmm0
    divsd -192(%rsp), %xmm0
    
    /* U*_L[3] = rho_L w_L N_L / D_L */
    movsd %xmm1, %xmm13
    mulsd %xmm4, %xmm13
    mulsd -72(%rsp), %xmm13
    divsd -192(%rsp), %xmm13
    
    /* U*_L[4] = (E_L N_L + p* q* - p_L u_L) / D_L */
    movsd -56(%rsp), %xmm11
    mulsd -72(%rsp), %xmm11
    movsd -200(%rsp), %xmm0
    mulsd -104(%rsp), %xmm0
    addsd %xmm0, %xmm11
    movsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm11
    divsd -192(%rsp), %xmm11
    
    /* Now compute flux = F_L + S_L(U*_L - U_L) */
    mov -16(%rbp), %rax
    imul $40, %r10, %rcx
    
    /* U_L[0] = rho_L */
    movsd %xmm14, %xmm0
    subsd %xmm1, %xmm0          /* U*_L[0] - U_L[0] */
    mulsd -40(%rsp), %xmm0      /* S_L * ... */
    addsd -112(%rsp), %xmm0     /* + F_L[0] */
    movsd %xmm0, 0(%rax, %rcx)
    
    /* U_L[1] = rho_L u_L */
    movsd %xmm15, %xmm0
    movsd -112(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    subsd %xmm14, %xmm0         /* U*_L[1] - U_L[1] */
    mulsd -40(%rsp), %xmm0
    addsd -120(%rsp), %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    
    /* U_L[2] = rho_L v_L */
    movsd %xmm0, %xmm14
    movsd -112(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    subsd %xmm0, %xmm14         /* U*_L[2] - U_L[2] */
    mulsd -40(%rsp), %xmm14
    addsd -128(%rsp), %xmm14
    movsd %xmm14, 16(%rax, %rcx)
    
    /* U_L[3] = rho_L w_L */
    movsd %xmm13, %xmm0
    movsd -112(%rsp), %xmm14
    mulsd %xmm4, %xmm14
    subsd %xmm14, %xmm0
    mulsd -40(%rsp), %xmm0
    addsd -136(%rsp), %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    
    /* U_L[4] = E_L */
    movsd %xmm11, %xmm0
    subsd -56(%rsp), %xmm0
    mulsd -40(%rsp), %xmm0
    addsd -144(%rsp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    
    jmp .next_face
    
.hllc_region3:
    /* Use F_R + S_R(U*_R - U_R) */
    /* D_R = S_R - q* */
    movsd -48(%rsp), %xmm0
    subsd -104(%rsp), %xmm0
    movsd %xmm0, -192(%rsp)
    
    /* p* = rho_L N_L (q* - u_L) + p_L */
    movsd %xmm1, %xmm14
    mulsd -72(%rsp), %xmm14
    movsd -104(%rsp), %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm5, %xmm14
    movsd %xmm14, -200(%rsp)
    
    /* U*_R[0] = rho_R N_R / D_R */
    movsd %xmm8, %xmm14
    mulsd -80(%rsp), %xmm14
    divsd -192(%rsp), %xmm14
    
    /* U*_R[1] = U*_R[0] * q* */
    movsd %xmm14, %xmm15
    mulsd -104(%rsp), %xmm15
    
    /* U*_R[2] = rho_R v_R N_R / D_R */
    movsd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    mulsd -80(%rsp), %xmm0
    divsd -192(%rsp), %xmm0
    
    /* U*_R[3] = rho_R w_R N_R / D_R */
    movsd %xmm8, %xmm13
    mulsd %xmm11, %xmm13
    mulsd -80(%rsp), %xmm13
    divsd -192(%rsp), %xmm13
    
    /* U*_R[4] = (E_R N_R + p* q* - p_R u_R) / D_R */
    movsd -64(%rsp), %xmm11
    mulsd -80(%rsp), %xmm11
    movsd -200(%rsp), %xmm0
    mulsd -104(%rsp), %xmm0
    addsd %xmm0, %xmm11
    movsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    subsd %xmm0, %xmm11
    divsd -192(%rsp), %xmm11
    
    /* flux = F_R + S_R(U*_R - U_R) */
    mov -16(%rbp), %rax
    imul $40, %r10, %rcx
    
    /* U_R[0] = rho_R */
    movsd %xmm14, %xmm0
    subsd %xmm8, %xmm0
    mulsd -48(%rsp), %xmm0
    addsd -152(%rsp), %xmm0
    movsd %xmm0, 0(%rax, %rcx)
    
    /* U_R[1] = rho_R u_R */
    movsd %xmm15, %xmm0
    movsd -152(%rsp), %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm0
    mulsd -48(%rsp), %xmm0
    addsd -160(%rsp), %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    
    /* U_R[2] = rho_R v_R */
    movsd %xmm0, %xmm14
    movsd -152(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    subsd %xmm0, %xmm14
    mulsd -48(%rsp), %xmm14
    addsd -168(%rsp), %xmm14
    movsd %xmm14, 16(%rax, %rcx)
    
    /* U_R[3] = rho_R w_R */
    movsd %xmm13, %xmm0
    movsd -152(%rsp), %xmm14
    mulsd %xmm11, %xmm14
    subsd %xmm14, %xmm0
    mulsd -48(%rsp), %xmm0
    addsd -176(%rsp), %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    
    /* U_R[4] = E_R */
    movsd %xmm11, %xmm0
    subsd -64(%rsp), %xmm0
    mulsd -48(%rsp), %xmm0
    addsd -184(%rsp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    
    jmp .next_face
    
.hllc_region4:
    /* Use F_R */
    mov -16(%rbp), %rax
    imul $40, %r10, %rcx
    movsd -152(%rsp), %xmm0
    movsd %xmm0, 0(%rax, %rcx)
    movsd -160(%rsp), %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    movsd -168(%rsp), %xmm0
    movsd %xmm0, 16(%rax, %rcx)
    movsd -176(%rsp), %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    movsd -184(%rsp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.use_hlle:
    /* F_HLLE calculation */
    /* F_L already computed above */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -112(%rsp)
    
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm5, %xmm14
    movsd %xmm14, -120(%rsp)
    
    movsd -112(%rsp), %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -128(%rsp)
    
    movsd -112(%rsp), %xmm14
    mulsd %xmm4, %xmm14
    movsd %xmm14, -136(%rsp)
    
    movsd -56(%rsp), %xmm14
    addsd %xmm5, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, -144(%rsp)
    
    /* F_R */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, -152(%rsp)
    
    movsd %xmm0, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm12, %xmm14
    movsd %xmm14, -160(%rsp)
    
    movsd -152(%rsp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -168(%rsp)
    
    movsd -152(%rsp), %xmm14
    mulsd %xmm11, %xmm14
    movsd %xmm14, -176(%rsp)
    
    movsd -64(%rsp), %xmm14
    addsd %xmm12, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -184(%rsp)
    
    movsd -40(%rsp), %xmm0      /* S_L */
    xorpd %xmm15, %xmm15
    
    comisd %xmm15, %xmm0
    jg .hlle_use_FL
    
    movsd -48(%rsp), %xmm0      /* S_R */
    comisd %xmm15, %xmm0
    jl .hlle_use_FR
    
    /* Use averaged flux */
    movsd -48(%rsp), %xmm0
    subsd -40(%rsp), %xmm0
    movsd %xmm0, -192(%rsp)     /* S_R - S_L */
    
    mov -16(%rbp), %rax
    imul $40, %r10, %rcx
    
    /* Process each component */
    /* Component 0: mass */
    movsd -48(%rsp), %xmm0
    mulsd -112(%rsp), %xmm0
    movsd -40(%rsp), %xmm14
    mulsd -152(%rsp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rsp), %xmm14
    mulsd -40(%rsp), %xmm14
    movsd %xmm8, %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rsp), %xmm0
    movsd %xmm0, 0(%rax, %rcx)
    
    /* Component 1: x-momentum */
    movsd -48(%rsp), %xmm0
    mulsd -120(%rsp), %xmm0
    movsd -40(%rsp), %xmm14
    mulsd -160(%rsp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rsp), %xmm14
    mulsd -40(%rsp), %xmm14
    movsd %xmm9, %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rsp), %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    
    /* Component 2: y-momentum */
    movsd -48(%rsp), %xmm0
    mulsd -128(%rsp), %xmm0
    movsd -40(%rsp), %xmm14
    mulsd -168(%rsp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rsp), %xmm14
    mulsd -40(%rsp), %xmm14
    movsd %xmm10, %xmm15
    subsd %xmm3, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rsp), %xmm0
    movsd %xmm0, 16(%rax, %rcx)
    
    /* Component 3: z-momentum */
    movsd -48(%rsp), %xmm0
    mulsd -136(%rsp), %xmm0
    movsd -40(%rsp), %xmm14
    mulsd -176(%rsp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rsp), %xmm14
    mulsd -40(%rsp), %xmm14
    movsd %xmm11, %xmm15
    subsd %xmm4, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rsp), %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    
    /* Component 4: energy */
    movsd -48(%rsp), %xmm0
    mulsd -144(%rsp), %xmm0
    movsd -40(%rsp), %xmm14
    mulsd -184(%rsp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rsp), %xmm14
    mulsd -40(%rsp), %xmm14
    movsd -64(%rsp), %xmm15
    subsd -56(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rsp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    
    jmp .next_face
    
.hlle_use_FL:
    mov -16(%rbp), %rax
    imul $40, %r10, %rcx
    movsd -112(%rsp), %xmm0
    movsd %xmm0, 0(%rax, %rcx)
    movsd -120(%rsp), %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    movsd -128(%rsp), %xmm0
    movsd %xmm0, 16(%rax, %rcx)
    movsd -136(%rsp), %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    movsd -144(%rsp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.hlle_use_FR:
    mov -16(%rbp), %rax
    imul $40, %r10, %rcx
    movsd -152(%rsp), %xmm0
    movsd %xmm0, 0(%rax, %rcx)
    movsd -160(%rsp), %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    movsd -168(%rsp), %xmm0
    movsd %xmm0, 16(%rax, %rcx)
    movsd -176(%rsp), %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    movsd -184(%rsp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    jmp .next_face
    
.zero_flux:
    mov -16(%rbp), %rax
    imul $40, %r10, %rcx
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax, %rcx)
    movsd %xmm0, 8(%rax, %rcx)
    movsd %xmm0, 16(%rax, %rcx)
    movsd %xmm0, 24(%rax, %rcx)
    movsd %xmm0, 32(%rax, %rcx)
    
.next_face:
    inc %r10
    jmp .loop_faces
    
.done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
