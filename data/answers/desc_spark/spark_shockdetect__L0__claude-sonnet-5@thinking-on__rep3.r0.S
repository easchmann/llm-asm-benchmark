    .text
    .globl spark_shockdetect
    .type  spark_shockdetect,@function

spark_shockdetect:
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, %xmm9           /* xmm9 = tiny, kept for whole loop   */
    movsd   .Lhalf(%rip), %xmm13   /* xmm13 = 0.5                        */
    movsd   .Ltenth(%rip), %xmm14  /* xmm14 = 0.1                        */
    movapd  .Lsignmask(%rip), %xmm15
    movapd  .Labsmask(%rip), %xmm10

    xorq    %rcx, %rcx             /* i = 0 */

.Lloop:
    imulq   $56, %rcx, %rax
    leaq    (%rsi,%rax), %r8       /* r8  = pointer to cell i-1 */
    leaq    56(%r8), %r9           /* r9  = pointer to cell i   */
    leaq    112(%r8), %r10         /* r10 = pointer to cell i+1 */

    /* ---------------- cell i-1 ---------------- */
    movsd   0x20(%r8), %xmm2       /* p_im1 */
    movsd   %xmm2, %xmm6            /* minp = p_im1 */
    movsd   (%r8), %xmm0             /* dens */
    maxsd   %xmm9, %xmm0              /* max(dens, tiny) */
    movsd   0x28(%r8), %xmm1         /* gamc */
    mulsd   %xmm2, %xmm1               /* gamc*pres */
    divsd   %xmm0, %xmm1               /* /max(dens,tiny) */
    sqrtsd  %xmm1, %xmm1               /* c_im1 */
    movsd   %xmm1, %xmm7                /* minc = c_im1 */
    movsd   0x08(%r8), %xmm4             /* velx_im1 */

    /* ---------------- cell i ------------------- */
    movsd   0x20(%r9), %xmm0       /* p_i   */
    minsd   %xmm0, %xmm6             /* minp update */
    movsd   (%r9), %xmm1              /* dens */
    maxsd   %xmm9, %xmm1               /* max(dens,tiny) */
    movsd   0x28(%r9), %xmm11          /* gamc */
    mulsd   %xmm0, %xmm11                /* gamc*p_i */
    divsd   %xmm1, %xmm11                /* /max(dens,tiny) */
    sqrtsd  %xmm11, %xmm11                /* c_i */
    minsd   %xmm11, %xmm7                  /* minc update */

    /* ---------------- cell i+1 ------------------ */
    movsd   0x20(%r10), %xmm3       /* p_ip1 */
    minsd   %xmm3, %xmm6              /* minp update */
    movsd   (%r10), %xmm1              /* dens */
    maxsd   %xmm9, %xmm1                /* max(dens,tiny) */
    movsd   0x28(%r10), %xmm11          /* gamc */
    mulsd   %xmm3, %xmm11                 /* gamc*p_ip1 */
    divsd   %xmm1, %xmm11                 /* /max(dens,tiny) */
    sqrtsd  %xmm11, %xmm11                  /* c_ip1 */
    minsd   %xmm11, %xmm7                    /* minc update */
    movsd   0x08(%r10), %xmm5                 /* velx_ip1 */

    /* divv = 0.5 * (velx_ip1 - velx_im1) */
    subsd   %xmm4, %xmm5
    mulsd   %xmm13, %xmm5

    /* gradp = |0.5 * (p_ip1 - p_im1)| */
    subsd   %xmm2, %xmm3
    mulsd   %xmm13, %xmm3
    andpd   %xmm10, %xmm3

    /* cond1: gradp >= 0.5*minp */
    mulsd   %xmm13, %xmm6
    ucomisd %xmm6, %xmm3
    setae   %al
    movzbl  %al, %r11d

    /* cond2: divv <= -(0.1*minc) */
    mulsd   %xmm14, %xmm7
    xorpd   %xmm15, %xmm7
    ucomisd %xmm7, %xmm5
    setbe   %al
    movzbl  %al, %eax

    andl    %r11d, %eax
    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rcx, %rdi
    jg      .Lloop

.Ldone:
    ret

    .size spark_shockdetect, . - spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3FE0000000000000      /* 0.5 */
.Ltenth:
    .quad 0x3FB999999999999A      /* 0.1 */

    .align 16
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x0000000000000000
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x0000000000000000
