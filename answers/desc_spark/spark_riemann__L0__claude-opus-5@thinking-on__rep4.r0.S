    .text
    .globl spark_riemann
    .type  spark_riemann,@function

/* void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * stack frame (184 bytes, 16-byte aligned):
 *     0.. 39  UL[0..4]
 *    40.. 79  UR[0..4]
 *    80..119  FL[0..4]
 *   120..159  FR[0..4]
 *
 * persistent xmm:
 *   xmm15 = tiny   xmm14 = SL   xmm13 = SR
 *   xmm12 = uL     xmm11 = uR
 *   xmm10 = rL     xmm9  = rR   xmm8 = pL   xmm7 = pR
 */

spark_riemann:
    sub     $184, %rsp

    movapd  %xmm0, %xmm15            /* tiny */
    mov     %rdx, %r10               /* L = qp            (+56 / iter) */
    lea     56(%rsi), %r11           /* R = qm + 7        (+56 / iter) */
    mov     %r9,  %rax               /* F = flux          (+40 / iter) */
    lea     1(%rdi), %rdi            /* face count = n+1              */
                                     /* rcx = shock       (+8  / iter) */

/* ------------------------------------------------------------------ */
.Lloop:
    movsd   0(%r10),  %xmm10         /* rL */
    movsd   32(%r10), %xmm8          /* pL */
    movsd   0(%r11),  %xmm9          /* rR */
    movsd   32(%r11), %xmm7          /* pR */

    /* degenerate check: (x < tiny && x > 0) for rL, rR, pL, pR */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm15, %xmm10
    jae     .Lchk2
    ucomisd %xmm2,  %xmm10
    ja      .Lzero
.Lchk2:
    ucomisd %xmm15, %xmm9
    jae     .Lchk3
    ucomisd %xmm2,  %xmm9
    ja      .Lzero
.Lchk3:
    ucomisd %xmm15, %xmm8
    jae     .Lchk4
    ucomisd %xmm2,  %xmm8
    ja      .Lzero
.Lchk4:
    ucomisd %xmm15, %xmm7
    jae     .Lsound
    ucomisd %xmm2,  %xmm7
    ja      .Lzero

/* ---- sound speeds and signal speeds ------------------------------ */
.Lsound:
    movsd   40(%r10), %xmm0          /* gamcL */
    mulsd   %xmm8,  %xmm0
    divsd   %xmm10, %xmm0
    sqrtsd  %xmm0,  %xmm0            /* cL */
    movsd   40(%r11), %xmm1          /* gamcR */
    mulsd   %xmm7,  %xmm1
    divsd   %xmm9,  %xmm1
    sqrtsd  %xmm1,  %xmm1            /* cR */

    movsd   8(%r10), %xmm12          /* uL */
    movsd   8(%r11), %xmm11          /* uR */

    movapd  %xmm12, %xmm14
    subsd   %xmm0,  %xmm14           /* uL - cL */
    movapd  %xmm11, %xmm2
    subsd   %xmm1,  %xmm2            /* uR - cR */
    minsd   %xmm2,  %xmm14           /* SL = (uL-cL < uR-cR) ? .. : .. */

    movapd  %xmm12, %xmm13
    addsd   %xmm0,  %xmm13           /* uL + cL */
    addsd   %xmm11, %xmm1            /* uR + cR */
    maxsd   %xmm1,  %xmm13           /* SR = (uL+cL > uR+cR) ? .. : .. */

/* ---- left conserved state and flux ------------------------------- */
    movsd   8(%r10),  %xmm0          /* vx (= uL) */
    movsd   16(%r10), %xmm1          /* vy */
    movsd   24(%r10), %xmm2          /* vz */

    movapd  %xmm0, %xmm3
    mulsd   %xmm0, %xmm3
    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm2, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3             /* u2L */

    movsd   %xmm10, 0(%rsp)          /* UL[0] = rL */
    movapd  %xmm10, %xmm4
    mulsd   %xmm0,  %xmm4            /* rL*vx */
    movsd   %xmm4,  8(%rsp)          /* UL[1] */
    movapd  %xmm10, %xmm5
    mulsd   %xmm1,  %xmm5
    movsd   %xmm5,  16(%rsp)         /* UL[2] */
    movapd  %xmm10, %xmm5
    mulsd   %xmm2,  %xmm5
    movsd   %xmm5,  24(%rsp)         /* UL[3] */
    movsd   .LChalf(%rip), %xmm5
    mulsd   %xmm10, %xmm5            /* 0.5*rL */
    mulsd   %xmm3,  %xmm5            /* *u2L */
    addsd   48(%r10), %xmm5          /* + rhoeL */
    movsd   %xmm5,  32(%rsp)         /* UL[4] */

    movsd   %xmm4,  80(%rsp)         /* FL[0] = rL*uL */
    movapd  %xmm4,  %xmm6
    mulsd   %xmm0,  %xmm6
    addsd   %xmm8,  %xmm6
    movsd   %xmm6,  88(%rsp)         /* FL[1] */
    movapd  %xmm4,  %xmm6
    mulsd   %xmm1,  %xmm6
    movsd   %xmm6,  96(%rsp)         /* FL[2] */
    movapd  %xmm4,  %xmm6
    mulsd   %xmm2,  %xmm6
    movsd   %xmm6,  104(%rsp)        /* FL[3] */
    addsd   %xmm8,  %xmm5            /* UL[4] + pL */
    mulsd   %xmm0,  %xmm5
    movsd   %xmm5,  112(%rsp)        /* FL[4] */

/* ---- right conserved state and flux ------------------------------ */
    movsd   8(%r11),  %xmm0
    movsd   16(%r11), %xmm1
    movsd   24(%r11), %xmm2

    movapd  %xmm0, %xmm3
    mulsd   %xmm0, %xmm3
    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm2, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3             /* u2R */

    movsd   %xmm9, 40(%rsp)          /* UR[0] = rR */
    movapd  %xmm9, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   %xmm4, 48(%rsp)          /* UR[1] */
    movapd  %xmm9, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 56(%rsp)          /* UR[2] */
    movapd  %xmm9, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, 64(%rsp)          /* UR[3] */
    movsd   .LChalf(%rip), %xmm5
    mulsd   %xmm9, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   48(%r11), %xmm5
    movsd   %xmm5, 72(%rsp)          /* UR[4] */

    movsd   %xmm4, 120(%rsp)         /* FR[0] = rR*uR */
    movapd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 128(%rsp)         /* FR[1] */
    movapd  %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 136(%rsp)         /* FR[2] */
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 144(%rsp)         /* FR[3] */
    addsd   %xmm7, %xmm5             /* UR[4] + pR */
    mulsd   %xmm0, %xmm5
    movsd   %xmm5, 152(%rsp)         /* FR[4] */

/* ---- hybrid HLL branch ------------------------------------------- */
    test    %r8, %r8
    jz      .Lhllc
    mov     0(%rcx), %rdx
    or      8(%rcx), %rdx
    jz      .Lhllc

    xorpd   %xmm0,  %xmm0
    ucomisd %xmm0,  %xmm14           /* SL > 0 ? */
    ja      .LcopyFL
    ucomisd %xmm0,  %xmm13           /* SR < 0 ? */
    jb      .LcopyFR

    movapd  %xmm13, %xmm5
    mulsd   %xmm14, %xmm5            /* SR*SL  */
    movapd  %xmm13, %xmm6
    subsd   %xmm14, %xmm6            /* SR-SL  */
    xor     %edx,  %edx
.Lhllloop:
    movsd   80(%rsp,%rdx,8),  %xmm0  /* FL[v] */
    mulsd   %xmm13, %xmm0            /* SR*FL  */
    movsd   120(%rsp,%rdx,8), %xmm1  /* FR[v] */
    mulsd   %xmm14, %xmm1            /* SL*FR  */
    subsd   %xmm1,  %xmm0
    movsd   40(%rsp,%rdx,8),  %xmm2  /* UR[v] */
    subsd   0(%rsp,%rdx,8),   %xmm2  /* -UL[v] */
    mulsd   %xmm5,  %xmm2
    addsd   %xmm2,  %xmm0
    divsd   %xmm6,  %xmm0
    movsd   %xmm0,  (%rax,%rdx,8)
    inc     %rdx
    cmp     $5, %rdx
    jb      .Lhllloop
    jmp     .Lnext

/* ---- HLLC ------------------------------------------------------- */
.Lhllc:
    xorpd   %xmm0,  %xmm0
    ucomisd %xmm0,  %xmm14
    jae     .LcopyFL                 /* SL >= 0 */

    movapd  %xmm14, %xmm2
    subsd   %xmm12, %xmm2            /* nL = SL - uL */
    movapd  %xmm13, %xmm3
    subsd   %xmm11, %xmm3            /* nR = SR - uR */

    movapd  %xmm9,  %xmm0
    mulsd   %xmm11, %xmm0            /* rR*uR */
    mulsd   %xmm3,  %xmm0            /* *(SR-uR) */
    movapd  %xmm10, %xmm1
    mulsd   %xmm12, %xmm1            /* rL*uL */
    mulsd   %xmm2,  %xmm1            /* *(SL-uL) */
    subsd   %xmm1,  %xmm0
    addsd   %xmm8,  %xmm0            /* + pL */
    subsd   %xmm7,  %xmm0            /* - pR  -> numerator */

    movapd  %xmm9,  %xmm1
    mulsd   %xmm3,  %xmm1            /* rR*nR */
    movapd  %xmm10, %xmm4
    mulsd   %xmm2,  %xmm4            /* rL*nL */
    subsd   %xmm4,  %xmm1            /* denominator */
    divsd   %xmm1,  %xmm0            /* qs */

    movapd  %xmm0,  %xmm6            /* qs */
    subsd   %xmm12, %xmm0            /* qs - uL */
    mulsd   %xmm4,  %xmm0            /* *(rL*nL) */
    addsd   %xmm8,  %xmm0
    movapd  %xmm0,  %xmm5            /* ps */

    xorpd   %xmm0,  %xmm0
    ucomisd %xmm0,  %xmm6
    jb      .Lqsneg
    /* qs >= 0 : left star state */
    mov     %rsp,  %rdx              /* U  = UL */
    lea     80(%rsp), %rsi           /* FF = FL */
    movapd  %xmm14, %xmm4            /* S = SL  */
    movapd  %xmm14, %xmm3
    subsd   %xmm6,  %xmm3            /* d = SL - qs ; n = nL (xmm2) */
    movapd  %xmm8,  %xmm1
    mulsd   %xmm12, %xmm1            /* pL*uL */
    jmp     .Lstar
.Lqsneg:
    ucomisd %xmm0,  %xmm13
    jb      .LcopyFR                 /* SR < 0 */
    lea     40(%rsp),  %rdx          /* U  = UR */
    lea     120(%rsp), %rsi          /* FF = FR */
    movapd  %xmm13, %xmm4            /* S = SR  */
    movapd  %xmm3,  %xmm2            /* n = nR  */
    movapd  %xmm13, %xmm3
    subsd   %xmm6,  %xmm3            /* d = SR - qs */
    movapd  %xmm7,  %xmm1
    mulsd   %xmm11, %xmm1            /* pR*uR */

.Lstar:
    /* xmm1=p*u  xmm2=n  xmm3=d  xmm4=S  xmm5=ps  xmm6=qs */
    movsd   (%rdx), %xmm9
    mulsd   %xmm2,  %xmm9
    divsd   %xmm3,  %xmm9            /* US[0] */

    movapd  %xmm9,  %xmm0
    subsd   (%rdx), %xmm0
    mulsd   %xmm4,  %xmm0
    addsd   (%rsi), %xmm0
    movsd   %xmm0,  (%rax)

    movapd  %xmm9,  %xmm0
    mulsd   %xmm6,  %xmm0            /* US[1] = US[0]*qs */
    subsd   8(%rdx), %xmm0
    mulsd   %xmm4,  %xmm0
    addsd   8(%rsi), %xmm0
    movsd   %xmm0,  8(%rax)

    movsd   16(%rdx), %xmm0
    mulsd   %xmm2,  %xmm0
    divsd   %xmm3,  %xmm0            /* US[2] */
    subsd   16(%rdx), %xmm0
    mulsd   %xmm4,  %xmm0
    addsd   16(%rsi), %xmm0
    movsd   %xmm0,  16(%rax)

    movsd   24(%rdx), %xmm0
    mulsd   %xmm2,  %xmm0
    divsd   %xmm3,  %xmm0            /* US[3] */
    subsd   24(%rdx), %xmm0
    mulsd   %xmm4,  %xmm0
    addsd   24(%rsi), %xmm0
    movsd   %xmm0,  24(%rax)

    movsd   32(%rdx), %xmm0
    mulsd   %xmm2,  %xmm0
    divsd   %xmm3,  %xmm0            /* U[4]*n/d */
    mulsd   %xmm6,  %xmm5            /* ps*qs */
    subsd   %xmm1,  %xmm5            /* - p*u */
    divsd   %xmm3,  %xmm5            /* /d */
    addsd   %xmm5,  %xmm0            /* US[4] */
    subsd   32(%rdx), %xmm0
    mulsd   %xmm4,  %xmm0
    addsd   32(%rsi), %xmm0
    movsd   %xmm0,  32(%rax)
    jmp     .Lnext

/* ---- tail paths -------------------------------------------------- */
.LcopyFL:
    movupd  80(%rsp),  %xmm0
    movupd  96(%rsp),  %xmm1
    movsd   112(%rsp), %xmm2
    movupd  %xmm0, (%rax)
    movupd  %xmm1, 16(%rax)
    movsd   %xmm2, 32(%rax)
    jmp     .Lnext

.LcopyFR:
    movupd  120(%rsp), %xmm0
    movupd  136(%rsp), %xmm1
    movsd   152(%rsp), %xmm2
    movupd  %xmm0, (%rax)
    movupd  %xmm1, 16(%rax)
    movsd   %xmm2, 32(%rax)
    jmp     .Lnext

.Lzero:
    xorpd   %xmm0, %xmm0
    movupd  %xmm0, (%rax)
    movupd  %xmm0, 16(%rax)
    movsd   %xmm0, 32(%rax)

.Lnext:
    add     $56, %r10
    add     $56, %r11
    add     $40, %rax
    add     $8,  %rcx
    dec     %rdi
    jnz     .Lloop

    add     $184, %rsp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LChalf:
    .quad 0x3fe0000000000000          /* 0.5 */

    .section .note.GNU-stack,"",@progbits
