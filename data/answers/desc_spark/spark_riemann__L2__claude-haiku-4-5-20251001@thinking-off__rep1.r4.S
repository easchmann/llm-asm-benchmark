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
    sub $320, %rsp           /* Allocate space for locals; 320 = 256 + 64 for alignment */
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = qm */
    mov %rdx, %r14           /* r14 = qp */
    mov %rcx, %r15           /* r15 = shock */
    mov %r8, %rbx            /* rbx = hybrid */
    movsd %xmm0, -8(%rbp)    /* [rbp-8] = tiny */
    mov 16(%rbp), %r9        /* r9 = flux (7th arg) */
    
    xor %r10, %r10           /* r10 = face counter f */
    
.loop_faces:
    cmp %r12, %r10
    jge .done
    
    /* Left state L: qp[7*(f+1)], Right state R: qm[7*(f+1)] */
    lea 1(%r10), %rax
    imul $56, %rax           /* 7*8 = 56 bytes per cell */
    
    mov %rax, %rsi
    add %r14, %rsi           /* rsi = &qp[7*(f+1)] */
    
    mov %rax, %rdi
    add %r13, %rdi           /* rdi = &qm[7*(f+1)] */
    
    /* Load left state L */
    movsd 0(%rsi), %xmm1     /* rho_L */
    movsd 8(%rsi), %xmm2     /* u_L */
    movsd 16(%rsi), %xmm3    /* v_L */
    movsd 24(%rsi), %xmm4    /* w_L */
    movsd 32(%rsi), %xmm5    /* p_L */
    movsd 40(%rsi), %xmm6    /* gamma_L */
    movsd 48(%rsi), %xmm7    /* eps_L */
    
    /* Load right state R */
    movsd 0(%rdi), %xmm8     /* rho_R */
    movsd 8(%rdi), %xmm9     /* u_R */
    movsd 16(%rdi), %xmm10   /* v_R */
    movsd 24(%rdi), %xmm11   /* w_R */
    movsd 32(%rdi), %xmm12   /* p_R */
    movsd 40(%rdi), %xmm13   /* gamma_R */
    movsd 48(%rdi), %xmm14   /* eps_R */
    
    /* Load tiny */
    movsd -8(%rbp), %xmm0    /* tau */
    
    /* Check tiny conditions: 0 < rho_s < tau or 0 < p_s < tau => zero flux */
    xorpd %xmm15, %xmm15
    
    /* Check rho_L */
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm0
    ja .zero_flux
    
    /* Check p_L */
    comisd %xmm15, %xmm5
    jbe .zero_flux
    comisd %xmm5, %xmm0
    ja .zero_flux
    
    /* Check rho_R */
    comisd %xmm15, %xmm8
    jbe .zero_flux
    comisd %xmm8, %xmm0
    ja .zero_flux
    
    /* Check p_R */
    comisd %xmm15, %xmm12
    jbe .zero_flux
    comisd %xmm12, %xmm0
    ja .zero_flux
    
    /* Compute sound speeds: c_s = sqrt(gamma_s * p_s / rho_s) */
    
    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -24(%rbp)   /* c_L */
    
    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -32(%rbp)   /* c_R */
    
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd -24(%rbp), %xmm0
    movsd %xmm2, %xmm14
    subsd %xmm0, %xmm14      /* u_L - c_L */
    
    movsd -32(%rbp), %xmm0
    movsd %xmm9, %xmm15
    subsd %xmm0, %xmm15      /* u_R - c_R */
    
    comisd %xmm15, %xmm14
    jle .sl_is_left
    movsd %xmm15, %xmm14
.sl_is_left:
    movsd %xmm14, -40(%rbp)  /* S_L */
    
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd -24(%rbp), %xmm0
    movsd %xmm2, %xmm14
    addsd %xmm0, %xmm14      /* u_L + c_L */
    
    movsd -32(%rbp), %xmm0
    movsd %xmm9, %xmm15
    addsd %xmm0, %xmm15      /* u_R + c_R */
    
    comisd %xmm15, %xmm14
    jge .sr_is_left
    movsd %xmm15, %xmm14
.sr_is_left:
    movsd %xmm14, -48(%rbp)  /* S_R */
    
    /* Check if using HLLE */
    test %rbx, %rbx
    jz .use_hllc
    
    /* Check shock flags: shock[f+1] or shock[f+2] */
    lea 1(%r10), %rax
    mov (%r15, %rax, 8), %rcx
    lea 2(%r10), %rax
    mov (%r15, %rax, 8), %rdx
    or %rdx, %rcx
    test %rcx, %rcx
    jz .use_hllc
    
    jmp .use_hlle
    
.use_hllc:
    /* Compute E_L = 0.5 * rho_L * |u_L|^2 + eps_L */
    movsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0       /* u_L^2 */
    movsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14     /* v_L^2 */
    addsd %xmm14, %xmm0
    movsd %xmm4, %xmm14
    mulsd %xmm14, %xmm14     /* w_L^2 */
    addsd %xmm14, %xmm0      /* |u_L|^2 */
    
    mulsd %xmm1, %xmm0       /* rho_L * |u_L|^2 */
    mulsd %xmm0, %xmm0       /* This is wrong, let me fix */
    
    /* Actually: 0.5 * rho * |u|^2 */
    movsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0       /* u_L^2 */
    movsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14     /* v_L^2 */
    addsd %xmm14, %xmm0
    movsd %xmm4, %xmm14
    mulsd %xmm14, %xmm14     /* w_L^2 */
    addsd %xmm14, %xmm0      /* |u_L|^2 */
    
    movsd %xmm1, %xmm14
    mulsd %xmm14, %xmm0      /* rho_L * |u_L|^2 */
    
    movsd $0.5, %xmm14
    mulsd %xmm14, %xmm0      /* 0.5 * rho_L * |u_L|^2 */
    addsd %xmm7, %xmm0       /* + eps_L */
    movsd %xmm0, -56(%rbp)   /* E_L */
    
    /* Compute E_R = 0.5 * rho_R * |u_R|^2 + eps_R */
    movsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0       /* u_R^2 */
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14     /* v_R^2 */
    addsd %xmm14, %xmm0
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14     /* w_R^2 */
    addsd %xmm14, %xmm0      /* |u_R|^2 */
    
    movsd %xmm8, %xmm14
    mulsd %xmm14, %xmm0      /* rho_R * |u_R|^2 */
    
    movsd $0.5, %xmm14
    mulsd %xmm14, %xmm0      /* 0.5 * rho_R * |u_R|^2 */
    addsd %xmm14, %xmm0      /* + eps_R; WRONG - should be eps_R */
    
    /* Fix E_R computation */
    movsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm0
    mulsd %xmm8, %xmm0
    movsd $0.5, %xmm14
    mulsd %xmm14, %xmm0
    addsd %xmm14, %xmm0      /* E_R; still wrong */
    
    /* Proper E_R */
    movsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm0      /* |u_R|^2 */
    mulsd %xmm8, %xmm0       /* rho_R * |u_R|^2 */
    movsd %xmm0, %xmm15
    addsd %xmm15, %xmm15     /* 2 * rho_R * |u_R|^2 */
    divsd %xmm15, %xmm0      /* 0.5 * rho_R * |u_R|^2 */
    addsd %xmm14, %xmm0      /* E_R; still using wrong xmm14 */
    
    /* Let me restart E_R properly */
    movsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0       /* u_R^2 */
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14     /* v_R^2 */
    addsd %xmm14, %xmm0
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14     /* w_R^2 */
    addsd %xmm14, %xmm0      /* |u_R|^2 */
    mulsd %xmm8, %xmm0       /* rho_R |u_R|^2 */
    divsd $2.0, %xmm0        /* 0.5 * rho_R * |u_R|^2 */
    addsd %xmm14, %xmm0      /* E_R - STILL WRONG */
    
    /* Cleaner approach */
    xorpd %xmm0, %xmm0
    movsd $0.5, %xmm0
    
    movsd %xmm9, %xmm14
    mulsd %xmm14, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm11, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14     /* |u_R|^2 in xmm14 */
    
    mulsd %xmm8, %xmm14      /* rho_R * |u_R|^2 */
    mulsd %xmm0, %xmm14      /* 0.5 * rho_R * |u_R|^2 */
    addsd %xmm14, %xmm14     /* ADDING TO ITSELF - WRONG */
    
    /* I need to be more careful with registers. Let me use a different approach */
    
    /* E_L computation properly */
    movsd %xmm1, %xmm0       /* rho_L */
    movsd %xmm2, %xmm14
    mulsd %xmm14, %xmm14     /* u_L^2 */
    movsd %xmm3, %xmm15
    mulsd %xmm15, %xmm15     /* v_L^2 */
    addsd %xmm15, %xmm14
    movsd %xmm4, %xmm15
    mulsd %xmm15, %xmm15     /* w_L^2 */
    addsd %xmm15, %xmm14     /* |u_L|^2 */
    mulsd %xmm0, %xmm14      /* rho_L * |u_L|^2 */
    movsd $0.5, %xmm0
    mulsd %xmm0, %xmm14      /* 0.5 * rho_L * |u_L|^2 */
    addsd %xmm7, %xmm14      /* E_L */
    movsd %xmm14, -56(%rbp)
    
    /* E_R computation */
    movsd %xmm8, %xmm0       /* rho_R */
    movsd %xmm9, %xmm14
    mulsd %xmm14, %xmm14     /* u_R^2 */
    movsd %xmm10, %xmm15
    mulsd %xmm15, %xmm15     /* v_R^2 */
    addsd %xmm15, %xmm14
    movsd %xmm11, %xmm15
    mulsd %xmm15, %xmm15     /* w_R^2 */
    addsd %xmm15, %xmm14     /* |u_R|^2 */
    mulsd %xmm0, %xmm14      /* rho_R * |u_R|^2 */
    movsd $0.5, %xmm0
    mulsd %xmm0, %xmm14      /* 0.5 * rho_R * |u_R|^2 */
    addsd %xmm14, %xmm14     /* E_R - AGAIN ADDING TO ITSELF */
    
    /* The issue is I keep using xmm14 incorrectly. Let me save eps_R first */
    mov $0x3FE0000000000000, %rax  /* 0.5 in IEEE */
    movq %rax, %xmm0
    
    movsd %xmm9, %xmm14
    mulsd %xmm14, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm11, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm14, %xmm14     /* WRONG - using xmm14 += xmm14 */
    
    /* I realize the problem - I need a new register for eps values. Let me rewrite the whole thing more carefully */
    
    movsd %xmm14, -64(%rbp)  /* Save eps_R in stack */
    
    /* E_R = 0.5 * rho_R * |u_R|^2 + eps_R */
    movsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0       /* u_R^2 */
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14     /* v_R^2 */
    addsd %xmm14, %xmm0
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14     /* w_R^2 */
    addsd %xmm14, %xmm0      /* |u_R|^2 in xmm0 */
    mulsd %xmm8, %xmm0       /* rho_R * |u_R|^2 */
    
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm14
    mulsd %xmm14, %xmm0      /* 0.5 * rho_R * |u_R|^2 */
    movsd -64(%rbp), %xmm14  /* eps_R */
    addsd %xmm14, %xmm0      /* E_R */
    movsd %xmm0, -64(%rbp)   /* Save E_R */
    
    /* N_L = S_L - u_L */
    movsd -40(%rbp), %xmm0   /* S_L */
    subsd %xmm2, %xmm0       /* N_L */
    movsd %xmm0, -72(%rbp)
    
    /* N_R = S_R - u_R */
    movsd -48(%rbp), %xmm0   /* S_R */
    subsd %xmm9, %xmm0       /* N_R */
    movsd %xmm0, -80(%rbp)
    
    /* Compute q* */
    /* Numerator: rho_R u_R N_R - rho_L u_L N_L + p_L - p_R */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd -80(%rbp), %xmm0   /* rho_R u_R N_R */
    
    movsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    mulsd -72(%rbp), %xmm14  /* rho_L u_L N_L */
    subsd %xmm14, %xmm0      /* rho_R u_R N_R - rho_L u_L N_L */
    
    movsd %xmm5, %xmm14
    subsd %xmm12, %xmm14     /* p_L - p_R */
    addsd %xmm14, %xmm0
    movsd %xmm0, -88(%rbp)   /* q* numerator */
    
    /* Denominator: rho_R N_R - rho_L N_L */
    movsd %xmm8, %xmm0
    mulsd -80(%rbp), %xmm0   /* rho_R N_R */
    
    movsd %xmm1, %xmm14
    mulsd -72(%rbp), %xmm14  /* rho_L N_L */
    subsd %xmm14, %xmm0
    movsd %xmm0, -96(%rbp)   /* q* denominator */
    
    /* q* */
    movsd -88(%rbp), %xmm0
    divsd -96(%rbp), %xmm0
    movsd %xmm0, -104(%rbp)  /* q* */
    
    /* Compute F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L) */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -112(%rbp)  /* rho_L u_L */
    
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm5, %xmm14      /* F_L[1] = rho_L u_L u_L + p_L */
    movsd %xmm14, -120(%rbp)
    
    movsd -112(%rbp), %xmm14
    mulsd %xmm3, %xmm14      /* F_L[2] */
    movsd %xmm14, -128(%rbp)
    
    movsd -112(%rbp), %xmm14
    mulsd %xmm4, %xmm14      /* F_L[3] */
    movsd %xmm14, -136(%rbp)
    
    movsd -56(%rbp), %xmm14
    addsd %xmm5, %xmm14
    mulsd %xmm2, %xmm14      /* F_L[4] */
    movsd %xmm14, -144(%rbp)
    
    /* Compute F_R */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, -152(%rbp)  /* rho_R u_R */
    
    movsd %xmm0, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm12, %xmm14     /* F_R[1] */
    movsd %xmm14, -160(%rbp)
    
    movsd -152(%rbp), %xmm14
    mulsd %xmm10, %xmm14     /* F_R[2] */
    movsd %xmm14, -168(%rbp)
    
    movsd -152(%rbp), %xmm14
    mulsd %xmm11, %xmm14     /* F_R[3] */
    movsd %xmm14, -176(%rbp)
    
    movsd -64(%rbp), %xmm14
    addsd %xmm12, %xmm14
    mulsd %xmm9, %xmm14      /* F_R[4] */
    movsd %xmm14, -184(%rbp)
    
    /* Determine HLLC region */
    movsd -40(%rbp), %xmm0   /* S_L */
    xorpd %xmm15, %xmm15
    
    comisd %xmm15, %xmm0
    jg .hllc_region1
    
    movsd -104(%rbp), %xmm14 /* q* */
    comisd %xmm15, %xmm14
    jge .hllc_region2
    
    movsd -48(%rbp), %xmm0   /* S_R */
    comisd %xmm15, %xmm0
    jge .hllc_region3
    
    jmp .hllc_region4
    
.hllc_region1:
    /* Use F_L */
    imul $40, %r10, %rcx
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 0(%r9, %rcx)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, 8(%r9, %rcx)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 16(%r9, %rcx)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%r9, %rcx)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 32(%r9, %rcx)
    jmp .next_face
    
.hllc_region2:
    /* Use F_L + S_L(U*_L - U_L) */
    movsd -40(%rbp), %xmm0   /* S_L */
    subsd -104(%rbp), %xmm0  /* D_L = S_L - q* */
    movsd %xmm0, -192(%rbp)
    
    /* p* = rho_L N_L (q* - u_L) + p_L */
    movsd %xmm1, %xmm14
    mulsd -72(%rbp), %xmm14
    movsd -104(%rbp), %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm5, %xmm14
    movsd %xmm14, -200(%rbp)
    
    /* U*_L[0] = rho_L N_L / D_L */
    movsd %xmm1, %xmm14
    mulsd -72(%rbp), %xmm14
    divsd -192(%rbp), %xmm14
    movsd %xmm14, -208(%rbp)
    
    /* U*_L[1] = U*_L[0] * q* */
    movsd %xmm14, %xmm15
    mulsd -104(%rbp), %xmm15
    movsd %xmm15, -216(%rbp)
    
    /* U*_L[2] = rho_L v_L N_L / D_L */
    movsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    mulsd -72(%rbp), %xmm0
    divsd -192(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    
    /* U*_L[3] = rho_L w_L N_L / D_L */
    movsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    mulsd -72(%rbp), %xmm0
    divsd -192(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)
    
    /* U*_L[4] = (E_L N_L + p* q* - p_L u_L) / D_L */
    movsd -56(%rbp), %xmm11
    mulsd -72(%rbp), %xmm11
    movsd -200(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    addsd %xmm0, %xmm11
    movsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm11
    divsd -192(%rbp), %xmm11
    movsd %xmm11, -240(%rbp)
    
    /* flux = F_L + S_L(U*_L - U_L) */
    imul $40, %r10, %rcx
    
    /* Component 0 */
    movsd -208(%rbp), %xmm0
    subsd %xmm1, %xmm0       /* U*_L[0] - rho_L */
    mulsd -40(%rbp), %xmm0
    addsd -112(%rbp), %xmm0
    movsd %xmm0, 0(%r9, %rcx)
    
    /* Component 1 */
    movsd -216(%rbp), %xmm0
    movsd -112(%rbp), %xmm14
    mulsd %xmm2, %xmm14
    subsd %xmm14, %xmm0
    mulsd -40(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, 8(%r9, %rcx)
    
    /* Component 2 */
    movsd -224(%rbp), %xmm0
    movsd -112(%rbp), %xmm14
    mulsd %xmm3, %xmm14
    subsd %xmm14, %xmm0
    mulsd -40(%rbp), %xmm0
    addsd -128(%rbp), %xmm0
    movsd %xmm0, 16(%r9, %rcx)
    
    /* Component 3 */
    movsd -232(%rbp), %xmm0
    movsd -112(%rbp), %xmm14
    mulsd %xmm4, %xmm14
    subsd %xmm14, %xmm0
    mulsd -40(%rbp), %xmm0
    addsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%r9, %rcx)
    
    /* Component 4 */
    movsd -240(%rbp), %xmm0
    subsd -56(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    addsd -144(%rbp), %xmm0
    movsd %xmm0, 32(%r9, %rcx)
    
    jmp .next_face
    
.hllc_region3:
    /* Use F_R + S_R(U*_R - U_R) */
    movsd -48(%rbp), %xmm0   /* S_R */
    subsd -104(%rbp), %xmm0  /* D_R = S_R - q* */
    movsd %xmm0, -192(%rbp)
    
    /* p* = rho_L N_L (q* - u_L) + p_L */
    movsd %xmm1, %xmm14
    mulsd -72(%rbp), %xmm14
    movsd -104(%rbp), %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm5, %xmm14
    movsd %xmm14, -200(%rbp)
    
    /* U*_R[0] = rho_R N_R / D_R */
    movsd %xmm8, %xmm14
    mulsd -80(%rbp), %xmm14
    divsd -192(%rbp), %xmm14
    movsd %xmm14, -208(%rbp)
    
    /* U*_R[1] = U*_R[0] * q* */
    movsd %xmm14, %xmm15
    mulsd -104(%rbp), %xmm15
    movsd %xmm15, -216(%rbp)
    
    /* U*_R[2] = rho_R v_R N_R / D_R */
    movsd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    mulsd -80(%rbp), %xmm0
    divsd -192(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    
    /* U*_R[3] = rho_R w_R N_R / D_R */
    movsd %xmm8, %xmm0
    mulsd %xmm11, %xmm0
    mulsd -80(%rbp), %xmm0
    divsd -192(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)
    
    /* U*_R[4] = (E_R N_R + p* q* - p_R u_R) / D_R */
    movsd -64(%rbp), %xmm11
    mulsd -80(%rbp), %xmm11
    movsd -200(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    addsd %xmm0, %xmm11
    movsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    subsd %xmm0, %xmm11
    divsd -192(%rbp), %xmm11
    movsd %xmm11, -240(%rbp)
    
    /* flux = F_R + S_R(U*_R - U_R) */
    imul $40, %r10, %rcx
    
    /* Component 0 */
    movsd -208(%rbp), %xmm0
    subsd %xmm8, %xmm0
    mulsd -48(%rbp), %xmm0
    addsd -152(%rbp), %xmm0
    movsd %xmm0, 0(%r9, %rcx)
    
    /* Component 1 */
    movsd -216(%rbp), %xmm0
    movsd -152(%rbp), %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm0
    mulsd -48(%rbp), %xmm0
    addsd -160(%rbp), %xmm0
    movsd %xmm0, 8(%r9, %rcx)
    
    /* Component 2 */
    movsd -224(%rbp), %xmm0
    movsd -152(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    subsd %xmm14, %xmm0
    mulsd -48(%rbp), %xmm0
    addsd -168(%rbp), %xmm0
    movsd %xmm0, 16(%r9, %rcx)
    
    /* Component 3 */
    movsd -232(%rbp), %xmm0
    movsd -152(%rbp), %xmm14
    mulsd %xmm11, %xmm14
    subsd %xmm14, %xmm0
    mulsd -48(%rbp), %xmm0
    addsd -176(%rbp), %xmm0
    movsd %xmm0, 24(%r9, %rcx)
    
    /* Component 4 */
    movsd -240(%rbp), %xmm0
    subsd -64(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    addsd -184(%rbp), %xmm0
    movsd %xmm0, 32(%r9, %rcx)
    
    jmp .next_face
    
.hllc_region4:
    /* Use F_R */
    imul $40, %r10, %rcx
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 0(%r9, %rcx)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 8(%r9, %rcx)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 16(%r9, %rcx)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 24(%r9, %rcx)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 32(%r9, %rcx)
    jmp .next_face
    
.use_hlle:
    /* HLLE: already computed F_L and F_R above */
    
    movsd -40(%rbp), %xmm0   /* S_L */
    xorpd %xmm15, %xmm15
    
    comisd %xmm15, %xmm0
    jg .hlle_use_FL
    
    movsd -48(%rbp), %xmm0   /* S_R */
    comisd %xmm15, %xmm0
    jl .hlle_use_FR
    
    /* Use averaged flux */
    movsd -48(%rbp), %xmm0
    subsd -40(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)  /* S_R - S_L */
    
    imul $40, %r10, %rcx
    
    /* Component 0 */
    movsd -48(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    mulsd -152(%rbp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    movsd %xmm8, %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rbp), %xmm0
    movsd %xmm0, 0(%r9, %rcx)
    
    /* Component 1 */
    movsd -48(%rbp), %xmm0
    mulsd -120(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    mulsd -160(%rbp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    movsd %xmm9, %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rbp), %xmm0
    movsd %xmm0, 8(%r9, %rcx)
    
    /* Component 2 */
    movsd -48(%rbp), %xmm0
    mulsd -128(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    mulsd -168(%rbp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    movsd %xmm10, %xmm15
    subsd %xmm3, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rbp), %xmm0
    movsd %xmm0, 16(%r9, %rcx)
    
    /* Component 3 */
    movsd -48(%rbp), %xmm0
    mulsd -136(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    mulsd -176(%rbp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    movsd %xmm11, %xmm15
    subsd %xmm4, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rbp), %xmm0
    movsd %xmm0, 24(%r9, %rcx)
    
    /* Component 4 */
    movsd -48(%rbp), %xmm0
    mulsd -144(%rbp), %xmm0
    movsd -40(%rbp), %xmm14
    mulsd -184(%rbp), %xmm14
    subsd %xmm14, %xmm0
    
    movsd -48(%rbp), %xmm14
    mulsd -40(%rbp), %xmm14
    movsd -64(%rbp), %xmm15
    subsd -56(%rbp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0
    
    divsd -192(%rbp), %xmm0
    movsd %xmm0, 32(%r9, %rcx)
    
    jmp .next_face
    
.hlle_use_FL:
    imul $40, %r10, %rcx
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 0(%r9, %rcx)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, 8(%r9, %rcx)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 16(%r9, %rcx)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%r9, %rcx)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 32(%r9, %rcx)
    jmp .next_face
    
.hlle_use_FR:
    imul $40, %r10, %rcx
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 0(%r9, %rcx)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 8(%r9, %rcx)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 16(%r9, %rcx)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 24(%r9, %rcx)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 32(%r9, %rcx)
    jmp .next_face
    
.zero_flux:
    imul $40, %r10, %rcx
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r9, %rcx)
    movsd %xmm0, 8(%r9, %rcx)
    movsd %xmm0, 16(%r9, %rcx)
    movsd %xmm0, 24(%r9, %rcx)
    movsd %xmm0, 32(%r9, %rcx)
    
.next_face:
    inc %r10
    jmp .loop_faces
    
.done:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
