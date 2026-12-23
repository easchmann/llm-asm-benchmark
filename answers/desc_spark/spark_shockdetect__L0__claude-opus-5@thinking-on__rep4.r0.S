/* spark_shockdetect: shock detector
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * call-id: 719929
 */

    .text

/* Compute the sound speed and the pressure of the cell whose 7-double
 * record starts at \off(%rcx).
 *   \cr <- sqrt(gamc * pres / max(dens, tiny))
 *   \pr <- pres
 * Uses %xmm7 as a scratch register, %xmm0 holds "tiny".
 */
    .macro SOUND off, cr, pr
    movsd   \off+0(%rcx), %xmm7         /* density            */
    maxsd   %xmm0, %xmm7                /* max(density, tiny) */
    movsd   \off+40(%rcx), \cr          /* gamc               */
    movsd   \off+32(%rcx), \pr          /* pressure           */
    mulsd   \pr, \cr                    /* gamc * pres        */
    divsd   %xmm7, \cr
    sqrtsd  \cr, \cr
    .endm

    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    .cfi_startproc

    movq    %rsi, %rcx                  /* rcx -> record of cell i-1 (i = 0) */
    xorl    %r9d, %r9d                  /* i = 0 */

    movapd  .LCabs(%rip),   %xmm12      /* 0x7fff... mask (abs)   */
    movapd  .LCsign(%rip),  %xmm13      /* 0x8000... mask (neg)   */
    movsd   .LChalf(%rip),  %xmm14      /* 0.5                    */
    movsd   .LCtenth(%rip), %xmm15      /* 0.1 (nearest double)   */

    /* preload cells i-1 and i for i = 0 */
    SOUND   0,  %xmm1, %xmm4            /* c[i-1], p[i-1] */
    SOUND   56, %xmm2, %xmm5            /* c[i]  , p[i]   */

    .p2align 4
.Lloop:
    SOUND   112, %xmm3, %xmm6           /* c[i+1], p[i+1] */

    /* minp = min(p[i-1], p[i], p[i+1]) */
    movapd  %xmm4, %xmm8
    minsd   %xmm5, %xmm8
    minsd   %xmm6, %xmm8

    /* minc = min(c[i-1], c[i], c[i+1]) */
    movapd  %xmm1, %xmm9
    minsd   %xmm2, %xmm9
    minsd   %xmm3, %xmm9

    /* gradp = |0.5 * (p[i+1] - p[i-1])| */
    movapd  %xmm6, %xmm10
    subsd   %xmm4, %xmm10
    mulsd   %xmm14, %xmm10
    andpd   %xmm12, %xmm10

    /* 0.5 * minp */
    mulsd   %xmm14, %xmm8

    /* cond1 = gradp >= 0.5 * minp */
    comisd  %xmm8, %xmm10
    setae   %al

    /* divv = 0.5 * (vx[i+1] - vx[i-1]) */
    movsd   120(%rcx), %xmm11           /* 112 + 8 : velx of cell i+1 */
    subsd   8(%rcx), %xmm11             /*       8 : velx of cell i-1 */
    mulsd   %xmm14, %xmm11

    /* -(0.1 * minc) */
    mulsd   %xmm15, %xmm9
    xorpd   %xmm13, %xmm9

    /* cond2 = -(0.1 * minc) >= divv */
    comisd  %xmm11, %xmm9
    setae   %r8b

    andb    %r8b, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx,%r9,8)

    /* slide the window: cell i-1 <- cell i, cell i <- cell i+1 */
    movapd  %xmm5, %xmm4
    movapd  %xmm6, %xmm5
    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2

    addq    $56, %rcx
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lloop

    ret
    .cfi_endproc
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.LCabs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LCsign:
    .quad   0x8000000000000000
    .quad   0x8000000000000000
.LChalf:
    .quad   0x3fe0000000000000           /* 0.5 */
.LCtenth:
    .quad   0x3fb999999999999a           /* 0.1 */

    .section .note.GNU-stack,"",@progbits
