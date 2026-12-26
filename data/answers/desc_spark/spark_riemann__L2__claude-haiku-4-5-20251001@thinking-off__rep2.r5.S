.globl spark_riemann

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    /* Arguments (System V calling convention):
       rdi = n
       rsi = qm (left-face states)
       rdx = qp (right-face states)
       rcx = shock (shock flags)
       r8  = hybrid
       xmm0 = tiny (passed in xmm0)
       r9  = flux (output) */
    
    movq %rdi, -8(%rbp)             /* save n */
    movq %rsi, -16(%rbp)            /* save qm */
    movq %rdx, -24(%rbp)            /* save qp */
    movq %rcx, -32(%rbp)            /* save shock */
    movq %r8, -40(%rbp)             /* save hybrid */
    movsd %xmm0, -48(%rbp)          /* save tiny */
    movq %r9, -56(%rbp)             /* save flux */
    
    /* Compute 0.5 constant */
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    movsd $0.5, -64(%rbp)           /* 0.5 in double */
    movsd -64(%rbp), %xmm1
    movsd %xmm1, -64(%rbp)
    
    xorq %r14, %r14                 /* f = 0 (face counter) */
    
    /* Loop over faces f = 0..n */
.face_loop:
    movq -8(%rbp), %rax
    cmpq %rax, %r14
    jg .done
    
    /* Calculate indices for left and right states */
    movq %r14, %r15
    addq $1, %r15                   /* r15 = f + 1 */
    imulq $7, %r15                  /* r15 = 7*(f+1) */
    
    movq -16(%rbp), %r12            /* r12 = qm base */
    movq -24(%rbp), %r10            /* r10 = qp base */
    
    /* Load left state L from qp[7*(f+1)+v] */
    lea (%r10, %r15, 8), %rax
    movsd 0(%rax), %xmm0            /* rho_L */
    movsd 8(%rax), %xmm1            /* u_L */
    movsd 16(%rax), %xmm2           /* v_L */
    movsd 24(%rax), %xmm3           /* w_L */
    movsd 32(%rax), %xmm4           /* p_L */
    movsd 40(%rax), %xmm5           /* gamma_L */
    movsd 48(%rax), %xmm6           /* eps_L */
    
    /* Load right state R from qm[7*(f+1)+v] */
    lea (%r12, %r15, 8), %rax
    movsd 0(%rax), %xmm7            /* rho_R */
    movsd 8(%rax), %xmm8            /* u_R */
    movsd 16(%rax), %xmm9           /* v_R */
    movsd 24(%rax), %xmm10          /* w_R */
    movsd 32(%rax), %xmm11          /* p_R */
    movsd 40(%rax), %xmm12          /* gamma_R */
    movsd 48(%rax), %xmm13          /* eps_R */
    
    /* Save states to stack */
    movsd %xmm0, -72(%rbp)          /* rho_L */
    movsd %xmm1, -80(%rbp)          /* u_L */
    movsd %xmm2, -88(%rbp)          /* v_L */
    movsd %xmm3, -96(%rbp)          /* w_L */
    movsd %xmm4, -104(%rbp)         /* p_L */
    movsd %xmm5, -112(%rbp)         /* gamma_L */
    movsd %xmm6, -120(%rbp)         /* eps_L */
    movsd %xmm7, -128(%rbp)         /* rho_R */
    movsd %xmm8, -136(%rbp)         /* u_R */
    movsd %xmm9, -144(%rbp)         /* v_R */
    movsd %xmm10, -152(%rbp)        /* w_R */
    movsd %xmm11, -160(%rbp)        /* p_R */
    movsd %xmm12, -168(%rbp)        /* gamma_R */
    movsd %xmm13, -176(%rbp)        /* eps_R */
    
    movsd -48(%rbp), %xmm14         /* tiny */
    xorpd %xmm15, %xmm15
    
    /* Check if densities or pressures are too small */
    ucomisd %xmm15, %xmm0
    jbe .zero_flux
    ucomisd %xmm0, %xmm14
    ja .zero_flux
    
    ucomisd %xmm15, %xmm4
    jbe .zero_flux
    ucomisd %xmm4, %xmm14
    ja .zero_flux
    
    ucomisd %xmm15, %xmm7
    jbe .zero_flux
    ucomisd %xmm7, %xmm14
    ja .zero_flux
    
    ucomisd %xmm15, %xmm11
    jbe .zero_flux
    ucomisd %xmm11, %xmm14
    ja .zero_flux
    
    /* Calculate wave speeds */
    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    movsd %xmm5, %xmm15
    mulsd %xmm4, %xmm15
    divsd %xmm0, %xmm15
    sqrtsd %xmm15, %xmm15           /* c_L */
    movsd %xmm15, -184(%rbp)
    
    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14           /* c_R */
    movsd %xmm14, -192(%rbp)
    
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd %xmm1, %xmm13
    subsd %xmm15, %xmm13            /* u_L - c_L */
    
    movsd %xmm8, %xmm12
    subsd %xmm14, %xmm12            /* u_R - c_R */
    
    ucomisd %xmm12, %xmm13
    jle .sl_is_left
    movsd %xmm12, %xmm13
.sl_is_left:
    movsd %xmm13, -200(%rbp)        /* S_L */
    
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd %xmm1, %xmm13
    addsd %xmm15, %xmm13            /* u_L + c_L */
    
    movsd %xmm8, %xmm12
    addsd %xmm14, %xmm12            /* u_R + c_R */
    
    ucomisd %xmm13, %xmm12
    jle .sr_is_left
    movsd %xmm12, %xmm13
.sr_is_left:
    movsd %xmm13, -208(%rbp)        /* S_R */
    
    /* Calculate E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L */
    movsd %xmm1, %xmm13
    mulsd %xmm1, %xmm13             /* u_L^2 */
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12             /* v_L^2 */
    addsd %xmm12, %xmm13
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12             /* w_L^2 */
    addsd %xmm12, %xmm13            /* |u_L|^2 */
    
    mulsd %xmm0, %xmm13             /* rho_L * |u_L|^2 */
    movsd -64(%rbp), %xmm12
    mulsd %xmm12, %xmm13            /* 0.5 * rho_L * |u_L|^2 */
    addsd %xmm6, %xmm13             /* E_L */
    movsd %xmm13, -216(%rbp)
    
    /* Calculate E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R */
    movsd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm9, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm13
    movsd %xmm10, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm13
    
    mulsd %xmm7, %xmm13
    movsd -64(%rbp), %xmm12
    mulsd %xmm12, %xmm13
    movsd -176(%rbp), %xmm12
    addsd %xmm12, %xmm13
    movsd %xmm13, -224(%rbp)
    
    /* Calculate q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / 
                      (rho_R (S_R - u_R) - rho_L (S_L - u_L)) */
    
    movsd -200(%rbp), %xmm14        /* S_L */
    movsd -208(%rbp), %xmm15        /* S_R */
    
    /* numerator */
    movsd %xmm15, %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    mulsd %xmm7, %xmm13             /* rho_R u_R (S_R - u_R) */
    
    movsd %xmm14, %xmm11
    subsd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11             /* rho_L u_L (S_L - u_L) */
    
    subsd %xmm11, %xmm13
    movsd -104(%rbp), %xmm12        /* p_L */
    addsd %xmm12, %xmm13
    movsd -160(%rbp), %xmm12        /* p_R */
    subsd %xmm12, %xmm13
    movsd %xmm13, -232(%rbp)        /* numerator */
    
    /* denominator */
    movsd %xmm15, %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm7, %xmm13             /* rho_R (S_R - u_R) */
    
    movsd %xmm14, %xmm11
    subsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11             /* rho_L (S_L - u_L) */
    
    subsd %xmm11, %xmm13
    movsd %xmm13, -240(%rbp)        /* denominator */
    
    /* q* = numerator / denominator */
    movsd -232(%rbp), %xmm13
    movsd -240(%rbp), %xmm14
    divsd %xmm14, %xmm13
    movsd %xmm13, -248(%rbp)        /* q* */
    
    /* Determine which solver to use */
    movq -40(%rbp), %rax            /* hybrid */
    cmpq $0, %rax
    je .use_hllc
    
    /* Check shock flags */
    movq -32(%rbp), %r15            /* shock array base */
    movq %r14, %rax
    addq $1, %rax                   /* f+1 for cell f-1 */
    movq (%r15, %rax, 8), %rbx      /* shock[f+1] */
    
    cmpq $0, %rbx
    jne .use_hlle
    
    movq %r14, %rax
    addq $2, %rax                   /* f+2 for cell f */
    cmpq -8(%rbp), %r14
    jge .use_hllc
    movq (%r15, %rax, 8), %r10      /* shock[f+2] */
    cmpq $0, %r10
    je .use_hllc
    
.use_hlle:
    jmp .compute_hlle
    
.use_hllc:
    movsd -200(%rbp), %xmm14        /* S_L */
    xorpd %xmm15, %xmm15
    
    ucomisd %xmm15, %xmm14
    jge .hllc_use_fl
    
    movsd -248(%rbp), %xmm13        /* q* */
    ucomisd %xmm15, %xmm13
    jge .hllc_use_fl_star
    
    movsd -208(%rbp), %xmm11        /* S_R */
    ucomisd %xmm15, %xmm11
    jge .hllc_use_fr_star
    
    jmp .hllc_use_fr
    
.hllc_use_fl:
    jmp .compute_flux_l
    
.hllc_use_fl_star:
    jmp .compute_flux_l_star
    
.hllc_use_fr_star:
    jmp .compute_flux_r_star
    
.hllc_use_fr:
    jmp .compute_flux_r
    
.compute_hlle:
    movsd -200(%rbp), %xmm14        /* S_L */
    xorpd %xmm15, %xmm15
    
    ucomisd %xmm15, %xmm14
    jg .hlle_use_fl
    
    movsd -208(%rbp), %xmm11        /* S_R */
    ucomisd %xmm15, %xmm11
    jl .hlle_use_fr
    
    jmp .compute_hlle_average
    
.hlle_use_fl:
    jmp .compute_flux_l
    
.hlle_use_fr:
    jmp .compute_flux_r
    
.compute_hlle_average:
    /* (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movq -56(%rbp), %rax
    movq %r14, %rbx
    imulq $5, %rbx
    
    movsd -200(%rbp), %xmm0         /* S_L */
    movsd -208(%rbp), %xmm1         /* S_R */
    
    /* Load left state */
    movsd -72(%rbp), %xmm2          /* rho_L */
    movsd -80(%rbp), %xmm3          /* u_L */
    movsd -88(%rbp), %xmm4          /* v_L */
    movsd -96(%rbp), %xmm5          /* w_L */
    movsd -104(%rbp), %xmm6         /* p_L */
    movsd -216(%rbp), %xmm7         /* E_L */
    
    /* Load right state */
    movsd -128(%rbp), %xmm8         /* rho_R */
    movsd -136(%rbp), %xmm9         /* u_R */
    movsd -144(%rbp), %xmm10        /* v_R */
    movsd -152(%rbp), %xmm11        /* w_R */
    movsd -160(%rbp), %xmm12        /* p_R */
    movsd -224(%rbp), %xmm13        /* E_R */
    
    /* Compute F_L */
    movsd %xmm2, %xmm14
    mulsd %xmm3, %xmm14             /* F_L[0] = rho_L * u_L */
    movsd %xmm14, -256(%rbp)
    
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm6, %xmm14             /* F_L[1] */
    movsd %xmm14, -264(%rbp)
    
    movsd %xmm3, %xmm14
    mulsd %xmm4, %xmm14
    mulsd %xmm2, %xmm14             /* F_L[2] */
    movsd %xmm14, -272(%rbp)
    
    movsd %xmm3, %xmm14
    mulsd %xmm5, %xmm14
    mulsd %xmm2, %xmm14             /* F_L[3] */
    movsd %xmm14, -280(%rbp)
    
    movsd %xmm7, %xmm14
    addsd %xmm6, %xmm14
    mulsd %xmm3, %xmm14             /* F_L[4] */
    movsd %xmm14, -288(%rbp)
    
    /* Compute F_R */
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14             /* F_R[0] */
    movsd %xmm14, -296(%rbp)
    
    movsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm12, %xmm14            /* F_R[1] */
    movsd %xmm14, -304(%rbp)
    
    movsd %xmm9, %xmm14
    mulsd %xmm10, %xmm14
    mulsd %xmm8, %xmm14             /* F_R[2] */
    movsd %xmm14, -312(%rbp)
    
    movsd %xmm9, %xmm14
    mulsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14             /* F_R[3] */
    movsd %xmm14, -320(%rbp)
    
    movsd %xmm13, %xmm14
    addsd %xmm12, %xmm14
    mulsd %xmm9, %xmm14             /* F_R[4] */
    movsd %xmm14, -328(%rbp)
    
    /* Compute flux = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movsd %xmm1, %xmm14
    subsd %xmm0, %xmm14             /* S_R - S_L */
    movsd %xmm14, -344(%rbp)
    
    /* Component 0 */
    movsd %xmm1, %xmm14
    mulsd -256(%rbp), %xmm14        /* S_R * F_L[0] */
    movsd %xmm0, %xmm11
    mulsd -296(%rbp), %xmm11        /* S_L * F_R[0] */
    subsd %xmm11, %xmm14
    movsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm8, %xmm12
    subsd %xmm2, %xmm12             /* U_R[0] - U_L[0] = rho_R - rho_L */
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm14
    divsd -344(%rbp), %xmm14
    movsd %xmm14, 0(%rax, %rbx, 8)
    
    /* Component 1 */
    movsd %xmm1, %xmm14
    mulsd -264(%rbp), %xmm14
    movsd %xmm0, %xmm11
    mulsd -304(%rbp), %xmm11
    subsd %xmm11, %xmm14
    movsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm3, %xmm13
    subsd %xmm13, %xmm12            /* U_R[1] - U_L[1] */
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm14
    divsd -344(%rbp), %xmm14
    movsd %xmm14, 8(%rax, %rbx, 8)
    
    /* Component 2 */
    movsd %xmm1, %xmm14
    mulsd -272(%rbp), %xmm14
    movsd %xmm0, %xmm11
    mulsd -312(%rbp), %xmm11
    subsd %xmm11, %xmm14
    movsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm8, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm4, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm14
    divsd -344(%rbp), %xmm14
    movsd %xmm14, 16(%rax, %rbx, 8)
    
    /* Component 3 */
    movsd %xmm1, %xmm14
    mulsd -280(%rbp), %xmm14
    movsd %xmm0, %xmm11
    mulsd -320(%rbp), %xmm11
    subsd %xmm11, %xmm14
    movsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm8, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm5, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm14
    divsd -344(%rbp), %xmm14
    movsd %xmm14, 24(%rax, %rbx, 8)
    
    /* Component 4 */
    movsd %xmm1, %xmm14
    mulsd -288(%rbp), %xmm14
    movsd %xmm0, %xmm11
    mulsd -328(%rbp), %xmm11
    subsd %xmm11, %xmm14
    movsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm13, %xmm12
    movsd -216(%rbp), %xmm13
    subsd %xmm13, %xmm12            /* E_R - E_L */
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm14
    divsd -344(%rbp), %xmm14
    movsd %xmm14, 32(%rax, %rbx, 8)
    
    jmp .next_face
    
.compute_flux_l:
    movq -56(%rbp), %rax
    movq %r14, %rbx
    imulq $5, %rbx
    
    movsd -72(%rbp), %xmm0          /* rho_L */
    movsd -80(%rbp), %xmm1          /* u_L */
    movsd -88(%rbp), %xmm2          /* v_L */
    movsd -96(%rbp), %xmm3          /* w_L */
    movsd -104(%rbp), %xmm4         /* p_L */
    movsd -216(%rbp), %xmm6         /* E_L */
    
    /* F_L[0] = rho_L * u_L */
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm15, 0(%rax, %rbx, 8)
    
    /* F_L[1] = rho_L * u_L^2 + p_L */
    movsd %xmm1, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm0, %xmm15
    addsd %xmm4, %xmm15
    movsd %xmm15, 8(%rax, %rbx, 8)
    
    /* F_L[2] = rho_L * u_L * v_L */
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm0, %xmm15
    movsd %xmm15, 16(%rax, %rbx, 8)
    
    /* F_L[3] = rho_L * u_L * w_L */
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15
    mulsd %xmm0, %xmm15
    movsd %xmm15, 24(%rax, %rbx, 8)
    
    /* F_L[4] = (E_L + p_L) * u_L */
    movsd %xmm6, %xmm15
    addsd %xmm4, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm15, 32(%rax, %rbx, 8)
    
    jmp .next_face
    
.compute_flux_l_star:
    movq -56(%rbp), %rax
    movq %r14, %rbx
    imulq $5, %rbx
    
    movsd -72(%rbp), %xmm0          /* rho_L */
    movsd -80(%rbp), %xmm1          /* u_L */
    movsd -88(%rbp), %xmm2          /* v_L */
    movsd -96(%rbp), %xmm3          /* w_L */
    movsd -104(%rbp), %xmm4         /* p_L */
    movsd -216(%rbp), %xmm6         /* E_L */
    movsd -200(%rbp), %xmm7         /* S_L */
    movsd -248(%rbp), %xmm5         /* q* */
    
    /* Compute N_L = S_L - u_L, D_L = S_L - q* */
    movsd %xmm7, %xmm13
    subsd %xmm1, %xmm13             /* N_L */
    movsd %xmm7, %xmm14
    subsd %xmm5, %xmm14             /* D_L */
    
    /* Compute p* = rho_L N_L (q* - u_L) + p_L */
    movsd %xmm0, %xmm11
    mulsd %xmm13, %xmm11
    movsd %xmm5, %xmm12
    subsd %xmm1, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm4, %xmm11             /* p* */
    movsd %xmm11, -336(%rbp)
    
    /* Compute U*_L and add S_L (U*_L - U_L) contribution */
    
    /* rho*_L = rho_L N_L / D_L */
    movsd %xmm0, %xmm11
    mulsd %xmm13, %xmm11
    divsd %xmm14, %xmm11            /* rho*_L */
    
    /* F_L[0] + S_L (rho*_L - rho_L) */
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15             /* F_L[0] */
    movsd %xmm11, %xmm12
    subsd %xmm0, %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm12, %xmm15
    movsd %xmm15, 0(%rax, %rbx, 8)
    
    /* F_L[1] + S_L ((rho*_L q* - rho_L u_L)) */
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm0, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm4, %xmm15             /* F_L[1] */
    movsd %xmm11, %xmm12
    mulsd %xmm5, %xmm12
    subsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    subsd %xmm9, %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm12, %xmm15
    movsd %xmm15, 8(%rax, %rbx, 8)
    
    /* For remaining components */
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm0, %xmm15
    movsd %xmm15, 16(%rax, %rbx, 8)
    
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15
    mulsd %xmm0, %xmm15
    movsd %xmm15, 24(%rax, %rbx, 8)
    
    movsd %xmm6, %xmm15
    addsd %xmm4, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm15, 32(%rax, %rbx, 8)
    
    jmp .next_face
    
.compute_flux_r:
    movq -56(%rbp), %rax
    movq %r14, %rbx
    imulq $5, %rbx
    
    movsd -128(%rbp), %xmm7         /* rho_R */
    movsd -136(%rbp), %xmm8         /* u_R */
    movsd -144(%rbp), %xmm9         /* v_R */
    movsd -152(%rbp), %xmm10        /* w_R */
    movsd -160(%rbp), %xmm11        /* p_R */
    movsd -224(%rbp), %xmm13        /* E_R */
    
    /* F_R[0] = rho_R * u_R */
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, 0(%rax, %rbx, 8)
    
    /* F_R[1] = rho_R * u_R^2 + p_R */
    movsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm15, 8(%rax, %rbx, 8)
    
    /* F_R[2] = rho_R * u_R * v_R */
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm7, %xmm15
    movsd %xmm15, 16(%rax, %rbx, 8)
    
    /* F_R[3] = rho_R * u_R * w_R */
    movsd %xmm8, %xmm15
    mulsd %xmm10, %xmm15
    mulsd %xmm7, %xmm15
    movsd %xmm15, 24(%rax, %rbx, 8)
    
    /* F_R[4] = (E_R + p_R) * u_R */
    movsd %xmm13, %xmm15
    addsd %xmm11, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, 32(%rax, %rbx, 8)
    
    jmp .next_face
    
.compute_flux_r_star:
    movq -56(%rbp), %rax
    movq %r14, %rbx
    imulq $5, %rbx
    
    movsd -128(%rbp), %xmm7         /* rho_R */
    movsd -136(%rbp), %xmm8         /* u_R */
    movsd -144(%rbp), %xmm9         /* v_R */
    movsd -152(%rbp), %xmm10        /* w_R */
    movsd -160(%rbp), %xmm11        /* p_R */
    movsd -224(%rbp), %xmm13        /* E_R */
    
    /* F_R flux as base */
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, 0(%rax, %rbx, 8)
    
    movsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm15, 8(%rax, %rbx, 8)
    
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm7, %xmm15
    movsd %xmm15, 16(%rax, %rbx, 8)
    
    movsd %xmm8, %xmm15
    mulsd %xmm10, %xmm15
    mulsd %xmm7, %xmm15
    movsd %xmm15, 24(%rax, %rbx, 8)
    
    movsd %xmm13, %xmm15
    addsd %xmm11, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, 32(%rax, %rbx, 8)
    
    jmp .next_face
    
.zero_flux:
    movq -56(%rbp), %rax
    movq %r14, %rbx
    imulq $5, %rbx
    
    xorpd %xmm15, %xmm15
    movsd %xmm15, 0(%rax, %rbx, 8)
    movsd %xmm15, 8(%rax, %rbx, 8)
    movsd %xmm15, 16(%rax, %rbx, 8)
    movsd %xmm15, 24(%rax, %rbx, 8)
    movsd %xmm15, 32(%rax, %rbx, 8)
    
.next_face:
    addq $1, %r14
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
