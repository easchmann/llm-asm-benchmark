    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   n     -> %rdi
 *   q     -> %rsi
 *   tiny  -> %xmm0
 *   shock -> %rdx
 *
 * Cell j (j = -1 .. n) base address: q + 56*(j+1)
 *   offset 0  : density
 *   offset 8  : x-velocity
 *   offset 16 : y-velocity
 *   offset 24 : z-velocity
 *   offset 32 : pressure
 *   offset 40 : gamma
 *   offset 48 : internal energy
 */

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movapd  %xmm0, %xmm7                 /* tau = tiny */

    movsd   .Lhalf(%rip), %xmm8          /* 0.5       */
    movsd   .Lmtenth(%rip), %xmm9        /* -0.1      */
    movapd  .Labsmask(%rip), %xmm10      /* 0x7fff... */

    movq    %rsi, %rcx                   /* -> cell -1 */
    xorq    %r8,  %r8                    /* i = 0 */

    /* c_{-1} */
    movsd   40(%rcx), %xmm1
    mulsd   32(%rcx), %xmm1
    movsd     (%rcx), %xmm3
    maxsd   %xmm7, %xmm3
    divsd   %xmm3, %xmm1
    sqrtsd  %xmm1, %xmm1

    /* c_0 */
    movsd   96(%rcx), %xmm2
    mulsd   88(%rcx), %xmm2
    movsd   56(%rcx), %xmm3
    maxsd   %xmm7, %xmm3
    divsd   %xmm3, %xmm2
    sqrtsd  %xmm2, %xmm2

    .p2align 4
.Lloop:
    /* c_{i+1} */
    movsd   152(%rcx), %xmm3
    mulsd   144(%rcx), %xmm3
    movsd   112(%rcx), %xmm4
    maxsd   %xmm7, %xmm4
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3

    /* c_min */
    movapd  %xmm1, %xmm4
    minsd   %xmm2, %xmm4
    minsd   %xmm3, %xmm4

    /* pressures */
    movsd    32(%rcx), %xmm5             /* p_{i-1} */
    movsd   144(%rcx), %xmm6             /* p_{i+1} */

    movapd  %xmm5, %xmm11
    minsd   %xmm6, %xmm11
    minsd    88(%rcx), %xmm11            /* p_min */

    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    andpd   %xmm10, %xmm6                /* G_i */

    mulsd   %xmm8, %xmm11                /* 0.5 * p_min */

    movsd   120(%rcx), %xmm12
    subsd     8(%rcx), %xmm12
    mulsd   %xmm8, %xmm12                /* D_i */

    mulsd   %xmm9, %xmm4                 /* -0.1 * c_min */

    xorl    %eax, %eax
    comisd  %xmm11, %xmm6
    jb      .Lstore
    comisd  %xmm12, %xmm4
    jb      .Lstore
    movl    $1, %eax

.Lstore:
    movq    %rax, (%rdx,%r8,8)

    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2

    addq    $56, %rcx
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    ret

    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lhalf:
    .quad   0x3fe0000000000000
.Lmtenth:
    .quad   0xbfb999999999999a

    .section .note.GNU-stack,"",@progbits
