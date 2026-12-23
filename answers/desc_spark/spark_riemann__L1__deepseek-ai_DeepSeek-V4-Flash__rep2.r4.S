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
    subq    $320, %rsp          /* Local storage */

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

    /* Compute addresses */
    /* L state: qp[7*(f-1)] */
    movq    %r11, %rax          /* f */
    decq    %rax                /* f-1 */
    imulq   $7, %rax, %rax
    leaq    (%r14,%rax,8), %rbx /* L = qp[7*(f-1)] */
    
    /* R state: qm[7*f] */
    movq    %r11, %rax
    imulq   $7, %rax, %rax
    leaq    (%r13,%rax,8), %rcx /* R = qm[7*f] */

    /* Load states */
    vmovupd (%rbx), %ymm0       /* L: rho,u,v,w,p,gamma,re */
    vmovupd (%rcx), %ymm1       /* R: rho,u,v,w,p,gamma,re */

    /* Check tiny condition */
    vmovsd  (%rbx), %xmm4       /* rho_L */
    vmovsd  32(%rbx), %xmm5     /* p_L */
    vmovsd  (%rcx), %xmm6       /* rho_R */
    vmovsd  32(%rcx), %xmm7     /* p_R */
    vxorpd  %xmm8, %xmm8, %xmm8
    vmovsd  -8(%rsp), %xmm9     /* tiny */

    /* Check rho_L > 0 && rho_L < tiny */
    vucomisd %xmm8, %xmm4
    jbe     .Lcheck_rhoR
    vucomisd %xmm9, %xmm4
    jb      .Lzero_flux
.Lcheck_rhoR:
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
    /* Compute c_L = sqrt(gamma_L * p_L / rho_L) */
    vmovsd  (%rbx), %xmm0       /* rho_L */
    vmovsd  32(%rbx), %xmm1     /* p_L */
    vmovsd  48(%rbx), %xmm2     /* gamma_L */
    vmulsd  %xmm2, %xmm1, %xmm3 /* gamma*p */
    vdivsd  %xmm0, %xmm3, %xmm3 /* gamma*p/rho */
    vsqrtsd %xmm3, %xmm3, %xmm3 /* c_L */
    vmovsd  %xmm3, -16(%rsp)    /* c_L */

    /* Compute c_R = sqrt(gamma_R * p_R / rho_R) */
    vmovsd  (%rcx), %xmm0       /* rho_R */
    vmovsd  32(%rcx), %xmm1     /* p_R */
    vmovsd  48(%rcx), %xmm2     /* gamma_R */
    vmulsd  %xmm2, %xmm1, %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3 /* c_R */
    vmovsd  %xmm3, -24(%rsp)    /* c_R */

    /* SL = min(u_L - c_L, u_R - c_R) */
    vmovsd  8(%rbx), %xmm0      /* u_L */
    vsubsd  -16(%rsp), %xmm0, %xmm0 /* u_L - c_L */
    vmovsd  8(%rcx), %xmm1      /* u_R */
    vsubsd  -24(%rsp), %xmm1, %xmm1 /* u_R - c_R */
    vminsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -32(%rsp)    /* SL */

    /* SR = max(u_L + c_L, u_R + c_R) */
    vmovsd  8(%rbx), %xmm0      /* u_L */
    vaddsd  -16(%rsp), %xmm0, %xmm0 /* u_L + c_L */
    vmovsd  8(%rcx), %xmm1      /* u_R */
    vaddsd  -24(%rsp), %xmm1, %xmm1 /* u_R + c_R */
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -40(%rsp)    /* SR */

    /* Compute E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L */
    vmovsd  (%rbx), %xmm0       /* rho_L */
    vmovsd  8(%rbx), %xmm1      /* u_L */
    vmulsd  %xmm1, %xmm1, %xmm2 /* u_L^2 */
    vmovsd  16(%rbx), %xmm3     /* v_L */
    vmulsd  %xmm3, %xmm3, %xmm4 /* v_L^2 */
    vaddsd  %xmm2, %xmm4, %xmm2
    vmovsd  24(%rbx), %xmm3     /* w_L */
    vmulsd  %xmm3, %xmm3, %xmm4 /* w_L^2 */
    vaddsd  %xmm2, %xmm4, %xmm2 /* u^2+v^2+w^2 */
    vmulsd  %xmm0, %xmm2, %xmm2 /* rho*... */
    vmovsd  .Lhalf(%rip), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2 /* 0.5*rho*... */
    vaddsd  56(%rbx), %xmm2, %xmm2 /* + re_L */
    vmovsd  %xmm2, -48(%rsp)    /* E_L */

    /* Compute E_R */
    vmovsd  (%rcx), %xmm0       /* rho_R */
    vmovsd  8(%rcx), %xmm1      /* u_R */
    vmulsd  %xmm1, %xmm1, %xmm2
    vmovsd  16(%rcx), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    vmovsd  24(%rcx), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  56(%rcx), %xmm2, %xmm2
    vmovsd  %xmm2, -56(%rsp)    /* E_R */

    /* Compute U_L (5 values) at -160..-128 */
    vmovsd  (%rbx), %xmm0       /* rho_L */
    vmovsd  %xmm0, -160(%rsp)   /* U_L[0] */
    vmovsd  8(%rbx), %xmm1      /* u_L */
    vmulsd  %xmm0, %xmm1, %xmm2 /* rho*u */
    vmovsd  %xmm2, -152(%rsp)   /* U_L[1] */
    vmovsd  16(%rbx), %xmm1     /* v_L */
    vmulsd  %xmm0, %xmm1, %xmm2 /* rho*v */
    vmovsd  %xmm2, -144(%rsp)   /* U_L[2] */
    vmovsd  24(%rbx), %xmm1     /* w_L */
    vmulsd  %xmm0, %xmm1, %xmm2 /* rho*w */
    vmovsd  %xmm2, -136(%rsp)   /* U_L[3] */
    vmovsd  -48(%rsp), %xmm2    /* E_L */
    vmovsd  %xmm2, -128(%rsp)   /* U_L[4] */

    /* Compute U_R (5 values) at -96..-64 */
    vmovsd  (%rcx), %xmm0       /* rho_R */
    vmovsd  %xmm0, -96(%rsp)    /* U_R[0] */
    vmovsd  8(%rcx), %xmm1      /* u_R */
    vmulsd  %xmm0, %xmm1, %xmm2 /* rho*u */
    vmovsd  %xmm2, -88(%rsp)    /* U_R[1] */
    vmovsd  16(%rcx), %xmm1     /* v_R */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -80(%rsp)    /* U_R[2] */
    vmovsd  24(%rcx), %xmm1     /* w_R */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, -72(%rsp)    /* U_R[3] */
    vmovsd  -56(%rsp), %xmm2    /* E_R */
    vmovsd  %xmm2, -64(%rsp)    /* U_R[4] */

    /* Compute F_L at -160..-128 (but we need separate for flux) */
    /* Use -160..-128 for F_L */
    vmovsd  (%rbx), %xmm0       /* rho_L */
    vmovsd  8(%rbx), %xmm1      /* u_L */
    vmulsd  %xmm0, %xmm1, %xmm2 /* rho*u */
    vmovsd  %xmm2, -160(%rsp)   /* F_L[0] */
    vmovsd  32(%rbx), %xmm2     /* p_L */
    vmulsd  %xmm1, %xmm1, %xmm3 /* u^2 */
    vmulsd  %xmm0, %xmm3, %xmm3 /* rho*u^2 */
    vaddsd  %xmm2, %xmm3, %xmm3 /* rho*u^2+p */
    vmovsd  %xmm3, -152(%rsp)   /* F_L[1] */
    vmovsd  16(%rbx), %xmm2     /* v_L */
    vmulsd  %xmm0, %xmm1, %xmm3 /* rho*u */
    vmulsd  %xmm3, %xmm2, %xmm3 /* rho*u*v */
    vmovsd  %xmm3, -144(%rsp)   /* F_L[2] */
    vmovsd  24(%rbx), %xmm2     /* w_L */
    vmulsd  %xmm0, %xmm1, %xmm3 /* rho*u */
    vmulsd  %xmm3, %xmm2, %xmm3 /* rho*u*w */
    vmovsd  %xmm3, -136(%rsp)   /* F_L[3] */
    vmovsd  -48(%rsp), %xmm2    /* E_L */
    vaddsd  32(%rbx), %xmm2, %xmm3 /* E+p */
    vmulsd  %xmm1, %xmm3, %xmm3 /* (E+p)*u */
    vmovsd  %xmm3, -128(%rsp)   /* F_L[4] */

    /* Compute F_R at -96..-64 */
    vmovsd  (%rcx), %xmm0       /* rho_R */
    vmovsd  8(%rcx), %xmm1      /* u_R */
    vmulsd  %xmm0, %xmm1, %xmm2 /* rho*u */
    vmovsd  %xmm2, -96(%rsp)    /* F_R[0] */
    vmovsd  32(%rcx), %xmm2     /* p_R */
    vmulsd  %xmm1, %xmm1, %xmm3 /* u^2 */
    vmulsd  %xmm0, %xmm3, %xmm3 /* rho*u^2 */
    vaddsd  %xmm2, %xmm3, %xmm3 /* rho*u^2+p */
    vmovsd  %xmm3, -88(%rsp)    /* F_R[1] */
    vmovsd  16(%rcx), %xmm2     /* v_R */
    vmulsd  %xmm0, %xmm1, %xmm3 /* rho*u */
    vmulsd  %xmm3, %xmm2, %xmm3 /* rho*u*v */
    vmovsd  %xmm3, -80(%rsp)    /* F_R[2] */
    vmovsd  24(%rcx), %xmm2     /* w_R */
    vmulsd  %xmm0, %xmm1, %xmm3 /* rho*u */
    vmulsd  %xmm3, %xmm2, %xmm3 /* rho*u*w */
    vmovsd  %xmm3, -72(%rsp)    /* F_R[3] */
    vmovsd  -56(%rsp), %xmm2    /* E_R */
    vaddsd  32(%rcx), %xmm2, %xmm3 /* E+p */
    vmulsd  %xmm1, %xmm3, %xmm3 /* (E+p)*u */
    vmovsd  %xmm3, -64(%rsp)    /* F_R[4] */

    /* Check hybrid and shock */
    cmpl    $0, %ebx
    je      .Ldo_hllc
    /* Check shock[f-1] */
    movq    %r11, %rax
    decq    %rax
    movq    (%r15,%rax,8), %rdx
    testq   %rdx, %rdx
    jne     .Ldo_hlle
    /* Check shock[f] */
    movq    %r11, %rax
    movq    (%r15,%rax,8), %rdx
    testq   %rdx, %rdx
    jne     .Ldo_hlle
    jmp     .Ldo_hllc

.Ldo_hlle:
    /* HLLE flux */
    vmovsd  -32(%rsp), %xmm0    /* SL */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jbe     .Lhlle_sl_pos       /* SL > 0 */
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vucomisd %xmm1, %xmm0
    jae     .Lhlle_sr_neg       /* SR < 0 */

    /* General HLLE: F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL) */
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vmovsd  -32(%rsp), %xmm1    /* SL */
    vsubsd  %xmm1, %xmm0, %xmm0 /* SR-SL */
    vmovsd  %xmm0, -200(%rsp)   /* denominator */

    movq    %r10, %rax
    imulq   $5, %r11, %rdx
    leaq    (%rax,%rdx,8), %r8  /* flux[f] */

    xorl    %ecx, %ecx
.Lhlle_loop:
    movslq  %ecx, %rdx
    imulq   $8, %rdx, %rdx

    vmovsd  -160(%rsp,%rdx), %xmm0 /* F_L[i] */
    vmovsd  -96(%rsp,%rdx), %xmm1  /* F_R[i] */
    vmovsd  -40(%rsp), %xmm2       /* SR */
    vmulsd  %xmm2, %xmm0, %xmm0    /* SR*F_L[i] */
    vmovsd  -32(%rsp), %xmm3       /* SL */
    vmulsd  %xmm3, %xmm1, %xmm1    /* SL*F_R[i] */
    vsubsd  %xmm1, %xmm0, %xmm0    /* SR*F_L - SL*F_R */

    vmovsd  -96(%rsp,%rdx), %xmm1  /* U_R[i] */
    vmovsd  -160(%rsp,%rdx), %xmm2 /* U_L[i] */
    vsubsd  %xmm2, %xmm1, %xmm1    /* U_R-U_L */
    vmovsd  -40(%rsp), %xmm2       /* SR */
    vmulsd  -32(%rsp), %xmm2, %xmm2 /* SR*SL */
    vmulsd  %xmm2, %xmm1, %xmm1    /* SR*SL*(U_R-U_L) */

    vaddsd  %xmm1, %xmm0, %xmm0    /* numerator */
    vdivsd  -200(%rsp), %xmm0, %xmm0 /* /denominator */

    vmovsd  %xmm0, (%r8,%rdx)
    incq    %rcx
    cmpq    $4, %rcx
    jle     .Lhlle_loop
    jmp     .Lnext_face

.Lhlle_sl_pos:
    /* SL > 0: F = F_L */
    movq    %r10, %rax
    imulq   $5, %r11, %rdx
    leaq    (%rax,%rdx,8), %rax
    vmovupd -160(%rsp), %ymm0
    vmovupd %ymm0, (%rax)
    movsd   -128(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lhlle_sr_neg:
    /* SR < 0: F = F_R */
    movq    %r10, %rax
    imulq   $5, %r11, %rdx
    leaq    (%rax,%rdx,8), %rax
    vmovupd -96(%rsp), %ymm0
    vmovupd %ymm0, (%rax)
    movsd   -64(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Ldo_hllc:
    /* HLLC flux */
    vmovsd  -32(%rsp), %xmm0    /* SL */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jae     .Lhllc_sl_ge_zero   /* SL >= 0 */

    /* Compute qs */
    vmovsd  (%rcx), %xmm2       /* rho_R */
    vmovsd  8(%rcx), %xmm3      /* u_R */
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vsubsd  %xmm3, %xmm0, %xmm4 /* SR-u_R */
    vmulsd  %xmm2, %xmm3, %xmm5 /* rho_R*u_R */
    vmulsd  %xmm5, %xmm4, %xmm5 /* term1 */

    vmovsd  (%rbx), %xmm2       /* rho_L */
    vmovsd  8(%rbx), %xmm3      /* u_L */
    vmovsd  -32(%rsp), %xmm1    /* SL */
    vsubsd  %xmm3, %xmm1, %xmm4 /* SL-u_L */
    vmulsd  %xmm2, %xmm3, %xmm6 /* rho_L*u_L */
    vmulsd  %xmm6, %xmm4, %xmm6 /* term2 */

    vsubsd  %xmm6, %xmm5, %xmm5 
    vmovsd  32(%rbx), %xmm6     /* p_L */
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  32(%rcx), %xmm6     /* p_R */
    vsubsd  %xmm6, %xmm5, %xmm5 /* numerator */

    /* denominator = rho_R*(SR-u_R) - rho_L*(SL-u_L) */
    vmovsd  (%rcx), %xmm2       /* rho_R */
    vmovsd  8(%rcx), %xmm3      /* u_R */
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vsubsd  %xmm3, %xmm0, %xmm4 /* SR-u_R */
    vmulsd  %xmm2, %xmm4, %xmm4

    vmovsd  (%rbx), %xmm2       /* rho_L */
    vmovsd  8(%rbx), %xmm3      /* u_L */
    vmovsd  -32(%rsp), %xmm1    /* SL */
    vsubsd  %xmm3, %xmm1, %xmm6 /* SL-u_L */
    vmulsd  %xmm2, %xmm6, %xmm6

    vsubsd  %xmm6, %xmm4, %xmm4 /* denominator */

    vdivsd  %xmm4, %xmm5, %xmm5 /* qs */
    vmovsd  %xmm5, -72(%rsp)    /* qs */

    /* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
    vmovsd  (%rbx), %xmm0       /* rho_L */
    vmovsd  8(%rbx), %xmm1      /* u_L */
    vmovsd  -32(%rsp), %xmm2    /* SL */
    vsubsd  %xmm1, %xmm2, %xmm2 /* SL-u_L */
    vmulsd  %xmm0, %xmm2, %xmm0 /* rho_L*(SL-u_L) */
    vmovsd  -72(%rsp), %xmm3    /* qs */
    vsubsd  %xmm1, %xmm3, %xmm3 /* qs-u_L */
    vmulsd  %xmm0, %xmm3, %xmm0
    vmovsd  32(%rbx), %xmm1     /* p_L */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -64(%rsp)    /* ps */

    /* Check qs >= 0 */
    vmovsd  -72(%rsp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jb      .Lqs_neg

    /* K=L, S=SL */
    movq    %rbx, %r14          /* K pointer = L */
    vmovsd  -32(%rsp), %xmm0    /* SL */
    vmovsd  %xmm0, -48(%rsp)    /* S */
    jmp     .Lcontinue_hllc

.Lqs_neg:
    /* Check SR >= 0 */
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jb      .Luse_R_hllc        /* SR < 0 */

    /* K=R, S=SR */
    movq    %rcx, %r14          /* K pointer = R */
    vmovsd  -40(%rsp), %xmm0    /* SR */
    vmovsd  %xmm0, -48(%rsp)    /* S */
    jmp     .Lcontinue_hllc

.Luse_R_hllc:
    /* F = F_R */
    movq    %r10, %rax
    imulq   $5, %r11, %rdx
    leaq    (%rax,%rdx,8), %rax
    vmovupd -96(%rsp), %ymm0
    vmovupd %ymm0, (%rax)
    movsd   -64(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lcontinue_hllc:
    /* d = S - qs */
    vmovsd  -48(%rsp), %xmm0    /* S */
    vmovsd  -72(%rsp), %xmm1    /* qs */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -56(%rsp)    /* d */

    /* Compute Us (at -200..-160) */
    /* Us[0] = rho_K*(S-u_K)/d */
    vmovsd  (%r14), %xmm0       /* rho_K */
    vmovsd  8(%r14), %xmm1      /* u_K */
    vmovsd  -48(%rsp), %xmm2    /* S */
    vsubsd  %xmm1, %xmm2, %xmm2 /* S-u_K */
    vmulsd  %xmm0, %xmm2, %xmm0 /* rho*(S-u) */
    vdivsd  -56(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, -200(%rsp)   /* Us[0] */

    /* Us[1] = qs * Us[0] */
    vmovsd  -72(%rsp), %xmm1    /* qs */
    vmulsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, -192(%rsp)   /* Us[1] */

    /* Us[2] = rho_K*v_K*(S-u_K)/d */
    vmovsd  (%r14), %xmm0       /* rho_K */
    vmovsd  16(%r14), %xmm1     /* v_K */
    vmulsd  %xmm0, %xmm1, %xmm0 /* rho*v */
    vmovsd  8(%r14), %xmm1      /* u_K */
    vmovsd  -48(%rsp), %xmm2    /* S */
    vsubsd  %xmm1, %xmm2, %xmm2 /* S-u_K */
    vmulsd  %xmm0, %xmm2, %xmm0
    vdivsd  -56(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, -184(%rsp)   /* Us[2] */

    /* Us[3] = rho_K*w_K*(S-u_K)/d */
    vmovsd  (%r14), %xmm0       /* rho_K */
    vmovsd  24(%r14), %xmm1     /* w_K */
    vmulsd  %xmm0, %xmm1, %xmm0 /* rho*w */
    vmovsd  8(%r14), %xmm1      /* u_K */
    vmovsd  -48(%rsp), %xmm2    /* S */
    vsubsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm0
    vdivsd  -56(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, -176(%rsp)   /* Us[3] */

    /* Compute E_K = 0.5*rho_K*(u_K^2+v_K^2+w_K^2) + re_K */
    vmovsd  (%r14), %xmm0       /* rho_K */
    vmovsd  8(%r14), %xmm1      /* u_K */
    vmulsd  %xmm1, %xmm1, %xmm2 /* u^2 */
    vmovsd  16(%r14), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm4 /* v^2 */
    vaddsd  %xmm2, %xmm4, %xmm2
    vmovsd  24(%r14), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm4 /* w^2 */
    vaddsd  %xmm2, %xmm4, %xmm2 /* sum */
    vmulsd  %xmm0, %xmm2, %xmm2 /* rho*sum */
    vmovsd  .Lhalf(%rip), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2 /* 0.5*rho*sum */
    vaddsd  56(%r14), %xmm2, %xmm2 /* + re */
    vmovsd  %xmm2, -88(%rsp)    /* E_K */

    /* Us[4] = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
    vmovsd  -88(%rsp), %xmm0    /* E_K */
    vmovsd  8(%r14), %xmm1      /* u_K */
    vmovsd  -48(%rsp), %xmm2    /* S */
    vsubsd  %xmm1, %xmm2, %xmm2 /* S-u_K */
    vmulsd  %xmm0, %xmm2, %xmm0
    vdivsd  -56(%rsp), %xmm0, %xmm0

    vmovsd  -64(%rsp), %xmm1    /* ps */
    vmovsd  -72(%rsp), %xmm2    /* qs */
    vmulsd  %xmm1, %xmm2, %xmm1 /* ps*qs */
    vmovsd  32(%r14), %xmm2     /* p_K */
    vmovsd  8(%r14), %xmm3      /* u_K */
    vmulsd  %xmm2, %xmm3, %xmm2 /* p_K*u_K */
    vsubsd  %xmm2, %xmm1, %xmm1
    vdivsd  -56(%rsp), %xmm1, %xmm1

    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -168(%rsp)   /* Us[4] */

    /* Now compute F = F_K + S*(Us - U_K) */
    /* Determine K side: is K pointer == rbx (L) ? */
    cmpq    %rbx, %r14
    je      .Luse_FL_hllc
    leaq    -96(%rsp), %r8      /* F_R */
    jmp     .Lhave_FK_hllc
.Luse_FL_hllc:
    leaq    -160(%rsp), %r8     /* F_L */
.Lhave_FK_hllc:

    /* U_K values: need to recompute using K pointer */
    /* Store U_K at -160..-128 (temporarily, don't overwrite F_L if we need it!) */
    /* We'll use -240..-208 for U_K */
    vmovsd  (%r14), %xmm0       /* rho_K */
    vmovsd  %xmm0, -240(%rsp)   /* U_K[0] */
    vmovsd  8(%r14), %xmm1      /* u_K */
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -232(%rsp)   /* U_K[1] */
    vmovsd  16(%r14), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -224(%rsp)   /* U_K[2] */
    vmovsd  24(%r14), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -216(%rsp)   /* U_K[3] */

    /* E_K already computed */
    vmovsd  -88(%rsp), %xmm1
    vmovsd  %xmm1, -208(%rsp)   /* U_K[4] */

    /* Compute flux = F_K + S*(Us - U_K) */
    movq    %r10, %rax
    imulq   $5, %r11, %rdx
    leaq    (%rax,%rdx,8), %rax

    xorl    %ecx, %ecx
.Lhllc_store:
    movslq  %ecx, %rdx
    imulq   $8, %rdx, %rdx

    vmovsd  (%r8,%rdx), %xmm0   /* F_K[i] */
    vmovsd  -200(%rsp,%rdx), %xmm1 /* Us[i] */
    vmovsd  -240(%rsp,%rdx), %xmm2 /* U_K[i] */
    vsubsd  %xmm2, %xmm1, %xmm1 /* Us-U_K */
    vmovsd  -48(%rsp), %xmm2    /* S */
    vmulsd  %xmm2, %xmm1, %xmm1 /* S*(Us-U_K) */
    vaddsd  %xmm1, %xmm0, %xmm0 /* F_K + ... */
    vmovsd  %xmm0, (%rax,%rdx)
    incq    %rcx
    cmpq    $4, %rcx
    jle     .Lhllc_store
    jmp     .Lnext_face

.Lhllc_sl_ge_zero:
    /* SL >= 0: F = F_L */
    movq    %r10, %rax
    imulq   $5, %r11, %rdx
    leaq    (%rax,%rdx,8), %rax
    vmovupd -160(%rsp), %ymm0
    vmovupd %ymm0, (%rax)
    movsd   -128(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lzero_flux:
    /* Set flux to zero */
    movq    %r10, %rax
    imulq   $5, %r11, %rdx
    leaq    (%rax,%rdx,8), %rax
    vxorps  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    movl    $0, 32(%rax)

.Lnext_face:
    incq    %r11
    jmp     .Lface_loop

.Ldone:
    addq    $320, %rsp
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
