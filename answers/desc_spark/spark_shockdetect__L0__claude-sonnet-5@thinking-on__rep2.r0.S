    .section .rodata
    .align 8
DBLMAX:
    .quad 0x7fefffffffffffff      /* DBL_MAX */
HALF:
    .quad 0x3fe0000000000000      /* 0.5 */
PT1:
    .quad 0x3fb999999999999a      /* 0.1 */
    .align 16
ABSMASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
SIGNMASK:
    .quad 0x8000000000000000, 0x8000000000000000

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    movsd   %xmm0, %xmm15          /* keep tiny safe */
    testq   %rdi, %rdi
    jz      .Ldone

    movq    %rdi, %rcx             /* rcx = remaining count */
    leaq    56(%rsi), %r8          /* r8 -> base of cell 0 (Q(i,v) = r8 + 56*i + 8*v) */

.Lloop:
    movsd   DBLMAX(%rip), %xmm14   /* minp */
    movsd   DBLMAX(%rip), %xmm13   /* minc */

    /* ---- ii = i-1 (offset -56) ---- */
    movsd   -56(%r8), %xmm0        /* dens */
    movsd   -24(%r8), %xmm1        /* pres */
    movsd   -16(%r8), %xmm2        /* gamc */
    movsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3           /* gamc*pres */
    maxsd   %xmm15, %xmm0          /* max(dens,tiny) */
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3           /* c */
    minsd   %xmm1, %xmm14
    minsd   %xmm3, %xmm13

    /* ---- ii = i (offset 0) ---- */
    movsd   (%r8), %xmm0
    movsd   32(%r8), %xmm1
    movsd   40(%r8), %xmm2
    movsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    maxsd   %xmm15, %xmm0
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm1, %xmm14
    minsd   %xmm3, %xmm13

    /* ---- ii = i+1 (offset 56) ---- */
    movsd   56(%r8), %xmm0
    movsd   88(%r8), %xmm1
    movsd   96(%r8), %xmm2
    movsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    maxsd   %xmm15, %xmm0
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm1, %xmm14
    minsd   %xmm3, %xmm13

    /* divv = 0.5*(VELX(i+1) - VELX(i-1)) */
    movsd   64(%r8), %xmm4         /* VELX(i+1) */
    movsd   -48(%r8), %xmm5        /* VELX(i-1) */
    subsd   %xmm5, %xmm4
    mulsd   HALF(%rip), %xmm4

    /* gradp = |0.5*(PRES(i+1) - PRES(i-1))| */
    movsd   88(%r8), %xmm6         /* PRES(i+1) */
    movsd   -24(%r8), %xmm7        /* PRES(i-1) */
    subsd   %xmm7, %xmm6
    mulsd   HALF(%rip), %xmm6
    andpd   ABSMASK(%rip), %xmm6

    /* cond1: gradp >= 0.5*minp */
    mulsd   HALF(%rip), %xmm14
    ucomisd %xmm14, %xmm6
    setae   %al

    /* cond2: -(0.1*minc) >= divv */
    mulsd   PT1(%rip), %xmm13
    xorpd   SIGNMASK(%rip), %xmm13
    ucomisd %xmm4, %xmm13
    setae   %r11b

    andb    %r11b, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx)

    addq    $56, %r8
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect
