    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* 
   spark_riemann(n, qm, qp, shock, hybrid, tiny, flux)
   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
*/

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $256, %rsp          /* Local storage */

    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* qm */
    movq    %rdx, %r14          /* qp */
    movq    %rcx, %r15          /* shock */
    movl    %r8d, %ebx          /* hybrid */
    movq    %r9, %r10           /* flux */

    vmovsd  %xmm0, -8(%rsp)     /* save tiny */

    xorl    %r11d, %r11d        /* f = 0 */

.Lface_loop:
    cmpq    %r12, %r11
    jg      .Ldone              /* if f > n, done */

    /* Compute indices */
    movq    %r11, %rax          /* f */
    decq    %rax                /* f-1 */
    imulq   $7, %rax, %rax
    leaq    (%r14,%rax,8), %rsi  /* address of qp[7*(f-1)+0] = L state */
    movq    %r11, %rax
    imulq   $7, %rax, %rax
    leaq    (%r13,%rax,8), %rdx  /* address of qm[7*f+0] = R state */

    /* Load states */
    vmovupd (%rsi), %ymm0       /* L: rho,u,v,w,p,gamma,re */
    vmovupd (%rdx), %ymm1       /* R: rho,u,v,w,p,gamma,re */

    /* Check tiny condition */
    vmovsd  (%rsi), %xmm4       /* rho_L */
    vmovsd  32(%rsi), %xmm5     /* p_L */
    vmovsd  (%rdx), %xmm6       /* rho_R */
    vmovsd  32(%rdx), %xmm7     /* p_R */
    vxorps  %xmm8, %xmm8, %xmm8
    vmovsd  -8(%rsp), %xmm9     /* tiny */

    /* Check each: if > 0 and < tiny */
    vucomisd %xmm8, %xmm4
    jbe     .Lcheck_rR
    vucomisd %xmm9, %xmm4
    jb      .Lzero_flux
.Lcheck_rR:
    vucomisd %xmm8, %xmm6
    jbe     .Lcheck_pL
    vucomisd %xmm9, %xmm6
    jb      .Lzero_flux
.Lcheck_pL:
    vucomisd %xmm8, %xmm5
    jbe     .Lcheck_pR
    vucomisd %xmm9, %xmm5
    jb      .Lzero_flux
.Lcheck_pR:
    vucomisd %xmm8, %xmm7
    jbe     .Lcompute
    vucomisd %xmm9, %xmm7
    jb      .Lzero_flux

.Lcompute:
    /* Compute c_L and c_R */
    vmovsd  (%rsi), %xmm0       /* rho_L */
    vmovsd  32(%rsi), %xmm1     /* p_L */
    vmovsd  48(%rsi), %xmm2     /* gamma_L */
    vmulsd  %xmm2, %xmm1, %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3
    vmovsd  %xmm3, -16(%rsp)    /* c_L */

    vmovsd  (%rdx), %xmm0       /* rho_R */
    vmovsd  32(%rdx), %xmm1     /* p_R */
    vmovsd  48(%rdx), %xmm2     /* gamma_R */
    vmulsd  %xmm2, %xmm1, %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3
    vmovsd  %xmm3, -24(%rsp)    /* c_R */

    /* SL = min(u_L - c_L, u_R - c_R) */
    vmovsd  8(%rsi), %xmm0      /* u_L */
    vmovsd  -16(%rsp), %xmm1    /* c_L */
    vsubsd  %xmm1, %xmm0, %xmm2 /* u_L - c_L */
    vmovsd  8(%rdx), %xmm0      /* u_R */
    vmovsd  -24(%rsp), %xmm1    /* c_R */
    vsubsd  %xmm1, %xmm0, %xmm3 /* u_R - c_R */
    vminsd  %xmm3, %xmm2, %xmm4
    vmovsd  %xmm4, -32(%rsp)    /* SL */

    /* SR = max(u_L + c_L, u_R + c_R) */
    vmovsd  8(%rsi), %xmm0
    vaddsd  -16(%rsp), %xmm0, %xmm2
    vmovsd  8(%rdx), %xmm0
    vaddsd  -24(%rsp), %xmm0, %xmm3
    vmaxsd  %xmm3, %xmm2, %xmm4
    vmovsd  %xmm4, -40(%rsp)    /* SR */

    /* Compute E_L, E_R */
    vmovsd  (%rsi), %xmm0       /* rho_L */
    vmovsd  8(%rsi), %xmm1      /* u_L */
    vmulsd  %xmm1, %xmm1, %xmm2
    vmovsd  16(%rsi), %xmm3     /* v_L */
    vmulsd  %xmm3, %xmm3, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    vmovsd  24(%rsi), %xmm3     /* w_L */
    vmulsd  %xmm3, %xmm3, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    movsd   .Lhalf(%rip), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm2
    vmovsd  56(%rsi), %xmm3     /* re_L */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, -48(%rsp)    /* E_L */

    vmovsd  (%rdx), %xmm0       /* rho_R */
    vmovsd  8(%rdx), %xmm1      /* u_R */
    vmulsd  %xmm1, %xmm1, %xmm2
    vmovsd  16(%rdx), %xmm3     /* v_R */
    vmulsd  %xmm3, %xmm3, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    vmovsd  24(%rdx), %xmm3     /* w_R */
    vmulsd  %xmm3, %xmm3, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vmovsd  56(%rdx), %xmm3     /* re_R */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, -56(%rsp)    /* E_R */

    /* Compute U_L (5 values stored at -160..-128) */
    vmovsd  (%rsi), %xmm0       /* rho_L */
    vmovsd  %xmm0, -160(%rsp)
    vmovsd  8(%rsi), %xmm1      /* u_L */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -152(%rsp)
    vmovsd  16(%rsi), %xmm1     /* v_L */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -144(%rsp)
    vmovsd  24(%rsi), %xmm1     /* w_L */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -136(%rsp)
    vmovsd  -48(%rsp), %xmm2    /* E_L */
    vmovsd  %xmm2, -128(%rsp)

    /* Compute U_R (5 values stored at -128..-96) */
    vmovsd  (%rdx), %xmm0       /* rho_R */
    vmovsd  %xmm0, -128(%rsp)
    vmovsd  8(%rdx), %xmm1      /* u_R */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -120(%rsp)
    vmovsd  16(%rdx), %xmm1     /* v_R */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -112(%rsp)
    vmovsd  24(%rdx), %xmm1     /* w_R */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -104(%rsp)
    vmovsd  -56(%rsp), %xmm2    /* E_R */
    vmovsd  %xmm2, -96(%rsp)

    /* Compute F_L (5 values stored at -80..-48) */
    vmovsd  (%rsi), %xmm0       /* rho_L */
    vmovsd  8(%rsi), %xmm1      /* u_L */
    vmulsd  %xmm0, %xmm1, %xmm2  /* rho*u */
    vmovsd  %xmm2, -80(%rsp)
    vmovsd  32(%rsi), %xmm2     /* p_L */
    vmulsd  %xmm1, %xmm1, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm3  /* rho*u^2 + p */
    vmovsd  %xmm3, -72(%rsp)
    vmovsd  16(%rsi), %xmm2     /* v_L */
    vmulsd  %xmm0, %xmm1, %xmm3  /* rho*u */
    vmulsd  %xmm2, %xmm3, %xmm3  /* rho*u*v */
    vmovsd  %xmm3, -64(%rsp)
    vmovsd  24(%rsi), %xmm2     /* w_L */
    vmulsd  %xmm2, %xmm3, %xmm3  /* rho*u*w */
    vmovsd  %xmm3, -56(%rsp)
    vmovsd  -48(%rsp), %xmm2    /* E_L */
    vaddsd  32(%rsi), %xmm2, %xmm4  /* E+p */
    vmulsd  %xmm1, %xmm4, %xmm4  /* (E+p)*u */
    vmovsd  %xmm4, -48(%rsp)

    /* Compute F_R (5 values stored at -40..-8) */
    vmovsd  (%rdx), %xmm0       /* rho_R */
    vmovsd  8(%rdx), %xmm1      /* u_R */
    vmulsd  %xmm0, %xmm1, %xmm2  /* rho*u */
    vmovsd  %xmm2, -40(%rsp)
    vmovsd  32(%rdx), %xmm2     /* p_R */
    vmulsd  %xmm1, %xmm1, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm3  /* rho*u^2 + p */
    vmovsd  %xmm3, -32(%rsp)
    vmovsd  16(%rdx), %xmm2     /* v_R */
    vmulsd  %xmm0, %xmm1, %xmm3  /* rho*u */
    vmulsd  %xmm2, %xmm3, %xmm3  /* rho*u*v */
    vmovsd  %xmm3, -24(%rsp)
    vmovsd  24(%rdx), %xmm2     /* w_R */
    vmulsd  %xmm2, %xmm3, %xmm3  /* rho*u*w */
    vmovsd  %xmm3, -16(%rsp)
    vmovsd  -56(%rsp), %xmm2    /* E_R */
    vaddsd  32(%rdx), %xmm2, %xmm4  /* E+p */
    vmulsd  %xmm1, %xmm4, %xmm4  /* (E+p)*u */
    vmovsd  %xmm4, -8(%rsp)

    /* Check hybrid and shock */
    cmpl    $0, %ebx
    je      .Lhllc
    movq    %r15, %rax
    movq    %r11, %rcx
    decq    %rcx
    movq    (%rax,%rcx,8), %rdx
    testq   %rdx, %rdx
    jne     .Lhlle
    movq    %r11, %rcx
    movq    (%rax,%rcx,8), %rdx
    testq   %rdx, %rdx
    jne     .Lhlle
    jmp     .Lhllc

.Lhlle:
    /* HLLE */
    vmovsd  -32(%rsp), %xmm0    /* SL */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jbe     .Lsl_pos            /* SL > 0 */
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vucomisd %xmm1, %xmm0
    jae     .Lsr_neg            /* SR < 0 */

    /* HLLE formula */
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vmovsd  -32(%rsp), %xmm1    /* SL */
    vsubsd  %xmm1, %xmm0, %xmm2 /* SR - SL */
    vmovsd  %xmm2, -88(%rsp)    /* save denom */

    /* Compute flux components */
    xorl    %ecx, %ecx
.Lhlle_loop:
    movslq  %ecx, %rax
    imulq   $8, %rax, %rax
    movsd   -80(%rsp,%rax), %xmm0 /* F_L[i] */
    movsd   -40(%rsp,%rax), %xmm1 /* F_R[i] */
    vmovsd  -40(%rsp), %xmm2      /* SR */
    vmulsd  %xmm2, %xmm0, %xmm0   /* SR*F_L[i] */
    vmovsd  -32(%rsp), %xmm2      /* SL */
    vmulsd  %xmm2, %xmm1, %xmm1   /* SL*F_R[i] */
    vsubsd  %xmm1, %xmm0, %xmm0   /* SR*F_L - SL*F_R */
    movsd   -128(%rsp,%rax), %xmm1 /* U_L[i] */
    movsd   -96(%rsp,%rax), %xmm3  /* U_R[i] */
    vsubsd  %xmm1, %xmm3, %xmm3    /* U_R - U_L */
    vmovsd  -40(%rsp), %xmm2       /* SR */
    vmulsd  -32(%rsp), %xmm2, %xmm2 /* SR*SL */
    vmulsd  %xmm2, %xmm3, %xmm3    /* SR*SL*(U_R-U_L) */
    vaddsd  %xmm3, %xmm0, %xmm0
    vdivsd  -88(%rsp), %xmm0, %xmm0
    /* Store to flux */
    movq    %r10, %rax
    imulq   $5, %r11, %rdx
    leaq    (%rax,%rdx,8), %rax
    movsd   %xmm0, (%rax,%rcx,8)
    incq    %rcx
    cmpq    $4, %rcx
    jle     .Lhlle_loop
    jmp     .Lnext

.Lsl_pos:
    /* F = F_L */
    movq    %r10, %rax
    imulq   $5, %r11, %rcx
    leaq    (%rax,%rcx,8), %rax
    vmovupd -80(%rsp), %ymm0
    vmovupd %ymm0, (%rax)
    movsd   -48(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext

.Lsr_neg:
    /* F = F_R */
    movq    %r10, %rax
    imulq   $5, %r11, %rcx
    leaq    (%rax,%rcx,8), %rax
    vmovupd -40(%rsp), %ymm0
    vmovupd %ymm0, (%rax)
    movsd   -8(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext

.Lhllc:
    /* HLLC */
    vmovsd  -32(%rsp), %xmm0    /* SL */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jae     .Lsl_ge_zero        /* SL >= 0 */

    /* Compute qs */
    vmovsd  -40(%rsp), %xmm0   /* SR */
    vmovsd  -32(%rsp), %xmm1   /* SL */
    /* numerator = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R */
    vmovsd  (%rdx), %xmm2      /* rho_R */
    vmovsd  8(%rdx), %xmm3     /* u_R */
    vsubsd  %xmm3, %xmm0, %xmm4  /* SR-u_R */
    vmulsd  %xmm2, %xmm3, %xmm5  /* rho_R*u_R */
    vmulsd  %xmm5, %xmm4, %xmm5  /* term1 */
    vmovsd  (%rsi), %xmm2      /* rho_L */
    vmovsd  8(%rsi), %xmm3     /* u_L */
    vsubsd  %xmm3, %xmm1, %xmm4  /* SL-u_L */
    vmulsd  %xmm2, %xmm3, %xmm6  /* rho_L*u_L */
    vmulsd  %xmm6, %xmm4, %xmm6  /* term2 */
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  32(%rsi), %xmm6    /* p_L */
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  32(%rdx), %xmm6    /* p_R */
    vsubsd  %xmm6, %xmm5, %xmm5  /* numerator */

    /* denominator = rho_R*(SR-u_R) - rho_L*(SL-u_L) */
    vmovsd  (%rdx), %xmm2       /* rho_R */
    vmovsd  8(%rdx), %xmm3      /* u_R */
    vsubsd  %xmm3, %xmm0, %xmm4 /* SR-u_R */
    vmulsd  %xmm2, %xmm4, %xmm4 /* rho_R*(SR-u_R) */
    vmovsd  (%rsi), %xmm2       /* rho_L */
    vmovsd  8(%rsi), %xmm3      /* u_L */
    vsubsd  %xmm3, %xmm1, %xmm6 /* SL-u_L */
    vmulsd  %xmm2, %xmm6, %xmm6 /* rho_L*(SL-u_L) */
    vsubsd  %xmm6, %xmm4, %xmm4
    vdivsd  %xmm4, %xmm5, %xmm5  /* qs */
    vmovsd  %xmm5, -72(%rsp)

    /* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
    vmovsd  (%rsi), %xmm0       /* rho_L */
    vmovsd  8(%rsi), %xmm1      /* u_L */
    vmovsd  -32(%rsp), %xmm2    /* SL */
    vsubsd  %xmm1, %xmm2, %xmm2  /* SL-u_L */
    vmulsd  %xmm0, %xmm2, %xmm0  /* rho_L*(SL-u_L) */
    vmovsd  -72(%rsp), %xmm3    /* qs */
    vsubsd  %xmm1, %xmm3, %xmm3  /* qs-u_L */
    vmulsd  %xmm0, %xmm3, %xmm0
    vmovsd  32(%rsi), %xmm1     /* p_L */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -64(%rsp)    /* ps */

    /* Check qs >= 0 */
    vmovsd  -72(%rsp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jb      .Lqs_neg
    /* K = L, S = SL */
    movq    %rsi, %r9           /* r9 = pointer to K */
    vmovsd  -32(%rsp), %xmm0    /* SL */
    vmovsd  %xmm0, -80(%rsp)    /* S */
    jmp     .Lcontinue_hllc

.Lqs_neg:
    /* Check SR >= 0 */
    vmovsd  -40(%rsp), %xmm0
    vucomisd %xmm1, %xmm0
    jb      .Luse_R             /* SR < 0 */
    /* K = R, S = SR */
    movq    %rdx, %r9
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vmovsd  %xmm0, -80(%rsp)    /* S */
    jmp     .Lcontinue_hllc

.Luse_R:
    /* F = F_R, skip */
    movq    %r10, %rax
    imulq   $5, %r11, %rcx
    leaq    (%rax,%rcx,8), %rax
    vmovupd -40(%rsp), %ymm0
    vmovupd %ymm0, (%rax)
    movsd   -8(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext

.Lcontinue_hllc:
    /* d = S - qs */
    vmovsd  -80(%rsp), %xmm0    /* S */
    vmovsd  -72(%rsp), %xmm1    /* qs */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -88(%rsp)    /* d */

    /* Compute Us */
    movq    %r9, %rax           /* K pointer */
    vmovsd  (%rax), %xmm0       /* rho_K */
    vmovsd  8(%rax), %xmm1      /* u_K */
    vmovsd  -80(%rsp), %xmm2    /* S */
    vsubsd  %xmm1, %xmm2, %xmm2  /* S-u_K */
    vmulsd  %xmm0, %xmm2, %xmm0  /* rho*(S-u) */
    vdivsd  -88(%rsp), %xmm0, %xmm3  /* Us[0] */
    vmovsd  %xmm3, -96(%rsp)

    vmovsd  -72(%rsp), %xmm1    /* qs */
    vmulsd  %xmm3, %xmm1, %xmm3  /* Us[1] */
    vmovsd  %xmm3, -104(%rsp)

    vmovsd  16(%rax), %xmm4     /* v_K */
    vmovsd  (%rax), %xmm0       /* rho_K */
    vmovsd  8(%rax), %xmm1      /* u_K */
    vmovsd  -80(%rsp), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm0
    vdivsd  -88(%rsp), %xmm0, %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5  /* Us[2] */
    vmovsd  %xmm5, -112(%rsp)

    vmovsd  24(%rax), %xmm4     /* w_K */
    vmovsd  (%rax), %xmm0
    vmovsd  8(%rax), %xmm1
    vmovsd  -80(%rsp), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm0
    vdivsd  -88(%rsp), %xmm0, %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6  /* Us[3] */
    vmovsd  %xmm6, -120(%rsp)

    /* E_K */
    vmovsd  56(%rax), %xmm0     /* re_K */
    vmovsd  (%rax), %xmm1       /* rho */
    vmovsd  8(%rax), %xmm2      /* u */
    vmulsd  %xmm2, %xmm2, %xmm3
    vmovsd  16(%rax), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  24(%rax), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    movsd   .Lhalf(%rip), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3  /* E_K */

    /* Us[4] = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
    vmovsd  (%rax), %xmm0
    vmovsd  8(%rax), %xmm1
    vmovsd  -80(%rsp), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vdivsd  -88(%rsp), %xmm2, %xmm2
    vmovsd  -64(%rsp), %xmm0   /* ps */
    vmovsd  -72(%rsp), %xmm1   /* qs */
    vmulsd  %xmm0, %xmm1, %xmm0
    vmovsd  32(%rax), %xmm1    /* p_K */
    vmovsd  8(%rax), %xmm4     /* u_K */
    vmulsd  %xmm1, %xmm4, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vdivsd  -88(%rsp), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, -128(%rsp)

    /* Now compute F = F_K + S*(Us - U_K) */
    /* Determine F_K pointer */
    cmpq    %rsi, %r9
    je      .Luse_FL
    leaq    -40(%rsp), %r8      /* F_R */
    jmp     .Lhave_FK
.Luse_FL:
    leaq    -80(%rsp), %r8      /* F_L */
.Lhave_FK:
    /* Compute U_K values */
    vmovsd  (%r9), %xmm0        /* rho_K */
    vmovsd  %xmm0, -160(%rsp)
    vmovsd  8(%r9), %xmm1       /* u_K */
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -152(%rsp)
    vmovsd  16(%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -144(%rsp)
    vmovsd  24(%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -136(%rsp)
    /* E_K (recompute) */
    vmovsd  56(%r9), %xmm1
    vmovsd  (%r9), %xmm2
    vmovsd  8(%r9), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm4
    vmovsd  16(%r9), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vmovsd  24(%r9), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    movsd   .Lhalf(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, -128(%rsp)

    /* Compute flux = F_K + S*(Us - U_K) */
    movq    %r10, %rax
    imulq   $5, %r11, %rcx
    leaq    (%rax,%rcx,8), %rax
    xorl    %ecx, %ecx
.Lhllc_store:
    movslq  %ecx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   (%r8,%rdx), %xmm0   /* F_K[i] */
    movsd   -96(%rsp,%rdx), %xmm1 /* Us[i] */
    movsd   -160(%rsp,%rdx), %xmm2 /* U_K[i] */
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  -80(%rsp), %xmm2    /* S */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%rax,%rdx)
    incq    %rcx
    cmpq    $4, %rcx
    jle     .Lhllc_store
    jmp     .Lnext

.Lsl_ge_zero:
    /* SL >= 0: F = F_L */
    movq    %r10, %rax
    imulq   $5, %r11, %rcx
    leaq    (%rax,%rcx,8), %rax
    vmovupd -80(%rsp), %ymm0
    vmovupd %ymm0, (%rax)
    movsd   -48(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext

.Lzero_flux:
    /* Set flux to zero */
    movq    %r10, %rax
    imulq   $5, %r11, %rcx
    leaq    (%rax,%rcx,8), %rax
    vxorps  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    movl    $0, 32(%rax)

.Lnext:
    incq    %r11
    jmp     .Lface_loop

.Ldone:
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lfunc_end:
    .size spark_riemann, .Lfunc_end - spark_riemann

.section .rodata
.Lhalf: .double 0.5

    .section .note.GNU-stack,"",@progbits
