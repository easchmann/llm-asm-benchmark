    .text
    .globl spark_riemann
    .type spark_riemann, @function

/*
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 * xmm0 = tiny, r9 = flux
 *
 * Stack frame (offsets from %rsp):
 *    0..39   UL[5]
 *   40..79   FL[5]
 *   80..119  UR[5]
 *  120..159  FR[5]
 *  160       tiny
 *  168       SL
 *  176       SR
 *  184       E_L
 *  192       E_R
 */

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $216, %rsp

    vmovsd  %xmm0, 160(%rsp)        /* tiny */

    mov     %rdi, %r12              /* n */
    mov     %rsi, %r13              /* qm */
    mov     %rdx, %r14              /* qp */

    xor     %r15, %r15              /* f = 0 */

.Lface_loop:
    /* L = &qp[7*f], R = &qm[7*(f+1)] */
    imul    $56, %r15, %rax
    lea     (%r14,%rax), %rbx       /* L */
    lea     56(%r13,%rax), %r10     /* R */

    /* output pointer: flux + 40*f */
    imul    $40, %r15, %rax
    lea     (%r9,%rax), %r11

    /* ---------- tiny check ---------- */
    vmovsd  160(%rsp), %xmm15       /* tiny */
    vmovsd  0(%rbx), %xmm0          /* rho_L */
    vmovsd  32(%rbx), %xmm1         /* p_L   */
    vmovsd  0(%r10), %xmm2          /* rho_R */
    vmovsd  32(%r10), %xmm3         /* p_R   */
    vxorpd  %xmm14, %xmm14, %xmm14

    vcmpltsd %xmm15, %xmm0, %xmm4
    vcmpltsd %xmm0, %xmm14, %xmm5
    vandpd  %xmm5, %xmm4, %xmm4

    vcmpltsd %xmm15, %xmm1, %xmm6
    vcmpltsd %xmm1, %xmm14, %xmm7
    vandpd  %xmm7, %xmm6, %xmm6
    vorpd   %xmm6, %xmm4, %xmm4

    vcmpltsd %xmm15, %xmm2, %xmm6
    vcmpltsd %xmm2, %xmm14, %xmm7
    vandpd  %xmm7, %xmm6, %xmm6
    vorpd   %xmm6, %xmm4, %xmm4

    vcmpltsd %xmm15, %xmm3, %xmm6
    vcmpltsd %xmm3, %xmm14, %xmm7
    vandpd  %xmm7, %xmm6, %xmm6
    vorpd   %xmm6, %xmm4, %xmm4

    vmovmskpd %xmm4, %eax
    test    $1, %eax
    jz      .Lno_tiny

    vxorpd  %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, 0(%r11)
    vmovsd  %xmm5, 8(%r11)
    vmovsd  %xmm5, 16(%r11)
    vmovsd  %xmm5, 24(%r11)
    vmovsd  %xmm5, 32(%r11)
    jmp     .Lnext_face

.Lno_tiny:
    /* ---------- sound speeds, SL, SR ---------- */
    vmovsd  40(%rbx), %xmm4         /* gamma_L */
    vmulsd  %xmm1, %xmm4, %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4
    vsqrtsd %xmm4, %xmm4, %xmm4     /* c_L */

    vmovsd  40(%r10), %xmm5         /* gamma_R */
    vmulsd  %xmm3, %xmm5, %xmm5
    vdivsd  %xmm2, %xmm5, %xmm5
    vsqrtsd %xmm5, %xmm5, %xmm5     /* c_R */

    vmovsd  8(%rbx), %xmm6          /* u_L */
    vmovsd  8(%r10), %xmm7          /* u_R */

    vsubsd  %xmm4, %xmm6, %xmm8
    vsubsd  %xmm5, %xmm7, %xmm9
    vminsd  %xmm9, %xmm8, %xmm8
    vmovsd  %xmm8, 168(%rsp)        /* SL */

    vaddsd  %xmm4, %xmm6, %xmm8
    vaddsd  %xmm5, %xmm7, %xmm9
    vmaxsd  %xmm9, %xmm8, %xmm8
    vmovsd  %xmm8, 176(%rsp)        /* SR */

    vmovsd  .LChalf(%rip), %xmm13

    /* ---------- left state ---------- */
    vmovsd  16(%rbx), %xmm10        /* v_L */
    vmovsd  24(%rbx), %xmm11        /* w_L */

    vmulsd  %xmm6, %xmm6, %xmm12
    vmulsd  %xmm10, %xmm10, %xmm8
    vaddsd  %xmm8, %xmm12, %xmm12
    vmulsd  %xmm11, %xmm11, %xmm8
    vaddsd  %xmm8, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vmulsd  %xmm13, %xmm12, %xmm12
    vaddsd  48(%rbx), %xmm12, %xmm12        /* E_L */

    vmovsd  %xmm0, 0(%rsp)
    vmulsd  %xmm6, %xmm0, %xmm14            /* rho_L*u_L */
    vmovsd  %xmm14, 8(%rsp)
    vmulsd  %xmm10, %xmm0, %xmm15
    vmovsd  %xmm15, 16(%rsp)
    vmulsd  %xmm11, %xmm0, %xmm15
    vmovsd  %xmm15, 24(%rsp)
    vmovsd  %xmm12, 32(%rsp)

    vmovsd  %xmm14, 40(%rsp)
    vmulsd  %xmm6, %xmm14, %xmm15
    vaddsd  %xmm1, %xmm15, %xmm15
    vmovsd  %xmm15, 48(%rsp)
    vmulsd  %xmm10, %xmm14, %xmm15
    vmovsd  %xmm15, 56(%rsp)
    vmulsd  %xmm11, %xmm14, %xmm15
    vmovsd  %xmm15, 64(%rsp)
    vaddsd  %xmm1, %xmm12, %xmm15
    vmulsd  %xmm6, %xmm15, %xmm15
    vmovsd  %xmm15, 72(%rsp)

    vmovsd  %xmm12, 184(%rsp)               /* E_L */

    /* ---------- right state ---------- */
    vmovsd  16(%r10), %xmm10        /* v_R */
    vmovsd  24(%r10), %xmm11        /* w_R */

    vmulsd  %xmm7, %xmm7, %xmm12
    vmulsd  %xmm10, %xmm10, %xmm8
    vaddsd  %xmm8, %xmm12, %xmm12
    vmulsd  %xmm11, %xmm11, %xmm8
    vaddsd  %xmm8, %xmm12, %xmm12
    vmulsd  %xmm2, %xmm12, %xmm12
    vmulsd  %xmm13, %xmm12, %xmm12
    vaddsd  48(%r10), %xmm12, %xmm12        /* E_R */

    vmovsd  %xmm2, 80(%rsp)
    vmulsd  %xmm7, %xmm2, %xmm14            /* rho_R*u_R */
    vmovsd  %xmm14, 88(%rsp)
    vmulsd  %xmm10, %xmm2, %xmm15
    vmovsd  %xmm15, 96(%rsp)
    vmulsd  %xmm11, %xmm2, %xmm15
    vmovsd  %xmm15, 104(%rsp)
    vmovsd  %xmm12, 112(%rsp)

    vmovsd  %xmm14, 120(%rsp)
    vmulsd  %xmm7, %xmm14, %xmm15
    vaddsd  %xmm3, %xmm15, %xmm15
    vmovsd  %xmm15, 128(%rsp)
    vmulsd  %xmm10, %xmm14, %xmm15
    vmovsd  %xmm15, 136(%rsp)
    vmulsd  %xmm11, %xmm14, %xmm15
    vmovsd  %xmm15, 144(%rsp)
    vaddsd  %xmm3, %xmm12, %xmm15
    vmulsd  %xmm7, %xmm15, %xmm15
    vmovsd  %xmm15, 152(%rsp)

    vmovsd  %xmm12, 192(%rsp)               /* E_R */

    /* ---------- solver selection ---------- */
    test    %r8, %r8
    jz      .Lhllc
    mov     (%rcx,%r15,8), %rax             /* shock[f]  = cell f-1 */
    test    %rax, %rax
    jnz     .Lhlle
    mov     8(%rcx,%r15,8), %rax            /* shock[f+1] = cell f */
    test    %rax, %rax
    jnz     .Lhlle

/* ========================= HLLC ========================= */
.Lhllc:
    /* live: xmm0=rho_L xmm1=p_L xmm2=rho_R xmm3=p_R xmm6=u_L xmm7=u_R */
    vmovsd  168(%rsp), %xmm8        /* SL */
    vmovsd  176(%rsp), %xmm9        /* SR */
    vxorpd  %xmm13, %xmm13, %xmm13

    vcomisd %xmm13, %xmm8           /* SL ? 0 */
    jb      .Lhllc_star             /* SL < 0 */
    lea     40(%rsp), %rsi          /* F = F_L */
    jmp     .Lstore5

.Lhllc_star:
    vsubsd  %xmm7, %xmm9, %xmm10    /* SR - u_R */
    vsubsd  %xmm6, %xmm8, %xmm11    /* SL - u_L */
    vmulsd  %xmm2, %xmm10, %xmm12   /* rho_R*(SR-u_R) */
    vmulsd  %xmm0, %xmm11, %xmm13   /* rho_L*(SL-u_L) */
    vsubsd  %xmm13, %xmm12, %xmm14  /* denominator */
    vmulsd  %xmm7, %xmm12, %xmm15   /* rho_R*u_R*(SR-u_R) */
    vmulsd  %xmm6, %xmm13, %xmm4    /* rho_L*u_L*(SL-u_L) */
    vsubsd  %xmm4, %xmm15, %xmm15
    vaddsd  %xmm1, %xmm15, %xmm15
    vsubsd  %xmm3, %xmm15, %xmm15
    vdivsd  %xmm14, %xmm15, %xmm15  /* qs */

    vsubsd  %xmm6, %xmm15, %xmm4    /* qs - u_L */
    vmulsd  %xmm13, %xmm4, %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4     /* ps */

    vxorpd  %xmm5, %xmm5, %xmm5
    vcomisd %xmm5, %xmm15           /* qs ? 0 */
    jb      .Lhllc_try_R            /* qs < 0 */

    /* K = L, S = SL */
    vmovsd  168(%rsp), %xmm12       /* S */
    vmovsd  0(%rbx), %xmm0          /* rho_K */
    vmovsd  8(%rbx), %xmm6          /* u_K */
    vmovsd  16(%rbx), %xmm10        /* v_K */
    vmovsd  24(%rbx), %xmm11        /* w_K */
    vmovsd  32(%rbx), %xmm1         /* p_K */
    vmovsd  184(%rsp), %xmm2        /* E_K */
    lea     0(%rsp), %rdi           /* U_K */
    lea     40(%rsp), %rsi          /* F_K */
    jmp     .Lhllc_star_compute

.Lhllc_try_R:
    vxorpd  %xmm5, %xmm5, %xmm5
    vcomisd %xmm5, %xmm9            /* SR ? 0 */
    jb      .Lhllc_use_FR           /* SR < 0 */

    /* K = R, S = SR */
    vmovsd  176(%rsp), %xmm12
    vmovsd  0(%r10), %xmm0
    vmovsd  8(%r10), %xmm6
    vmovsd  16(%r10), %xmm10
    vmovsd  24(%r10), %xmm11
    vmovsd  32(%r10), %xmm1
    vmovsd  192(%rsp), %xmm2
    lea     80(%rsp), %rdi
    lea     120(%rsp), %rsi
    jmp     .Lhllc_star_compute

.Lhllc_use_FR:
    lea     120(%rsp), %rsi
    jmp     .Lstore5

.Lhllc_star_compute:
    /* xmm15 = qs, xmm4 = ps, xmm12 = S,
     * xmm0 = rho_K, xmm6 = u_K, xmm10 = v_K, xmm11 = w_K,
     * xmm1 = p_K, xmm2 = E_K, rdi = U_K, rsi = F_K
     *
     * d = S - qs ; t = rho_K*(S-u_K)/d
     * Us = (t, t*qs, t*v_K, t*w_K,
     *       E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d)
     * F  = F_K + S*(Us - U_K)
     */
    vsubsd  %xmm15, %xmm12, %xmm13  /* d */
    vsubsd  %xmm6, %xmm12, %xmm14   /* S - u_K */
    vmulsd  %xmm0, %xmm14, %xmm3    /* rho_K*(S-u_K) */
    vdivsd  %xmm13, %xmm3, %xmm3    /* t */

    vsubsd  0(%rdi), %xmm3, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vaddsd  0(%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, 0(%r11)

    vmulsd  %xmm15, %xmm3, %xmm5
    vsubsd  8(%rdi), %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vaddsd  8(%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, 8(%r11)

    vmulsd  %xmm10, %xmm3, %xmm5
    vsubsd  16(%rdi), %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vaddsd  16(%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, 16(%r11)

    vmulsd  %xmm11, %xmm3, %xmm5
    vsubsd  24(%rdi), %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vaddsd  24(%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, 24(%r11)

    vmulsd  %xmm2, %xmm14, %xmm7    /* E_K*(S-u_K) */
    vdivsd  %xmm13, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm4, %xmm8    /* ps*qs */
    vmulsd  %xmm6, %xmm1, %xmm9     /* p_K*u_K */
    vsubsd  %xmm9, %xmm8, %xmm8
    vdivsd  %xmm13, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7     /* Us[4] */
    vsubsd  32(%rdi), %xmm7, %xmm7
    vmulsd  %xmm12, %xmm7, %xmm7
    vaddsd  32(%rsi), %xmm7, %xmm7
    vmovsd  %xmm7, 32(%r11)

    jmp     .Lnext_face

/* ========================= HLLE ========================= */
.Lhlle:
    vmovsd  168(%rsp), %xmm8        /* SL */
    vmovsd  176(%rsp), %xmm9        /* SR */
    vxorpd  %xmm13, %xmm13, %xmm13

    vcomisd %xmm13, %xmm8           /* SL ? 0 */
    ja      .Lhlle_FL               /* SL > 0 */
    vcomisd %xmm9, %xmm13           /* 0 ? SR */
    ja      .Lhlle_FR               /* 0 > SR, i.e. SR < 0 */

    vsubsd  %xmm8, %xmm9, %xmm10    /* SR - SL */
    vmulsd  %xmm8, %xmm9, %xmm11    /* SR*SL */

    vbroadcastsd %xmm9, %ymm12
    vbroadcastsd %xmm8, %ymm13
    vbroadcastsd %xmm11, %ymm14
    vbroadcastsd %xmm10, %ymm15

    vmovupd 40(%rsp), %ymm0         /* FL[0..3] */
    vmovupd 120(%rsp), %ymm1        /* FR[0..3] */
    vmovupd 80(%rsp), %ymm2         /* UR[0..3] */
    vmovupd 0(%rsp), %ymm3          /* UL[0..3] */

    vmulpd  %ymm12, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vsubpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r11)

    vmovsd  72(%rsp), %xmm0         /* FL[4] */
    vmovsd  152(%rsp), %xmm1        /* FR[4] */
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  112(%rsp), %xmm2        /* UR[4] */
    vsubsd  32(%rsp), %xmm2, %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm10, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r11)
    jmp     .Lnext_face

.Lhlle_FL:
    lea     40(%rsp), %rsi
    jmp     .Lstore5

.Lhlle_FR:
    lea     120(%rsp), %rsi
    jmp     .Lstore5

/* copy 5 doubles from (%rsi) to (%r11) */
.Lstore5:
    vmovsd  0(%rsi), %xmm0
    vmovsd  %xmm0, 0(%r11)
    vmovsd  8(%rsi), %xmm0
    vmovsd  %xmm0, 8(%r11)
    vmovsd  16(%rsi), %xmm0
    vmovsd  %xmm0, 16(%r11)
    vmovsd  24(%rsi), %xmm0
    vmovsd  %xmm0, 24(%r11)
    vmovsd  32(%rsi), %xmm0
    vmovsd  %xmm0, 32(%r11)

.Lnext_face:
    inc     %r15
    cmp     %r12, %r15
    jle     .Lface_loop

    vzeroupper
    add     $216, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
