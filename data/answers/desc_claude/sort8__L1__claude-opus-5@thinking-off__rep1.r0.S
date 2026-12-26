/* sort8: sort each consecutive group of 8 longs into ascending order.
 *
 *   void sort8(long n, long *a);     n = positive multiple of 8
 *
 * Main loop handles FOUR groups (32 longs = 256 B) per iteration: the data
 * is transposed so that ymm_k holds element k of each of the 4 groups, which
 * turns every comparator of a sorting network into a shuffle-free
 * vpcmpgtq + 2 x vblendvpd.  A cmov-based scalar tail finishes the
 * remaining 0..3 groups.  SSE2/AVX/AVX2 only.
 *
 * Sorting network (Batcher, 19 comparators, 7 layers):
 *   (0,1)(2,3)(4,5)(6,7) | (0,2)(1,3)(4,6)(5,7) | (1,2)(5,6)(0,4)(3,7)
 *   (1,5)(2,6) | (1,4)(3,6) | (2,4)(3,5) | (3,4)
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* (lo,hi) <- (min,max);  m,t are scratch ymm registers.
 * "vpcmpgtq b, a, d" sets d = (a > b) elementwise, signed 64-bit.
 */
.macro CMPV lo, hi, m, t
    vpcmpgtq  \hi, \lo, \m
    vblendvpd \m, \hi, \lo, \t
    vblendvpd \m, \lo, \hi, \hi
    vmovapd   \t, \lo
.endm

/* (ra,rb) <- (min,max);  t is a scratch gpr. */
.macro CMPS ra, rb, t
    movq    \ra, \t
    cmpq    \rb, \ra
    cmovgq  \rb, \ra
    cmovgq  \t,  \rb
.endm

sort8:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx
    shrq    $3, %rcx                /* number of 8-element groups */
    testq   %rcx, %rcx
    jz      .Ldone

    movq    %rcx, %rdx
    shrq    $2, %rdx                /* blocks of 4 groups */
    andq    $3, %rcx                /* leftover groups    */

    testq   %rdx, %rdx
    jz      .Ltail

    .p2align 4
.Lblock:
    /* ---- load 4 groups; keep the four "high" halves in ymm12..ymm15 --- */
    vmovupd   0(%rsi), %ymm0        /* g0[0..3] */
    vmovupd  64(%rsi), %ymm2        /* g1[0..3] */
    vmovupd 128(%rsi), %ymm4        /* g2[0..3] */
    vmovupd 192(%rsi), %ymm6        /* g3[0..3] */
    vmovupd  32(%rsi), %ymm12       /* g0[4..7] */
    vmovupd  96(%rsi), %ymm13       /* g1[4..7] */
    vmovupd 160(%rsi), %ymm14       /* g2[4..7] */
    vmovupd 224(%rsi), %ymm15       /* g3[4..7] */

    /* ---- transpose elements 0..3 into ymm0..ymm3 ---------------------- */
    vunpcklpd %ymm2, %ymm0, %ymm8
    vunpckhpd %ymm2, %ymm0, %ymm9
    vunpcklpd %ymm6, %ymm4, %ymm10
    vunpckhpd %ymm6, %ymm4, %ymm11
    vperm2f128 $0x20, %ymm10, %ymm8,  %ymm0   /* elem0 of g0..g3 */
    vperm2f128 $0x20, %ymm11, %ymm9,  %ymm1   /* elem1 */
    vperm2f128 $0x31, %ymm10, %ymm8,  %ymm2   /* elem2 */
    vperm2f128 $0x31, %ymm11, %ymm9,  %ymm3   /* elem3 */

    /* ---- transpose elements 4..7 into ymm4..ymm7 ---------------------- */
    vunpcklpd %ymm13, %ymm12, %ymm8
    vunpckhpd %ymm13, %ymm12, %ymm9
    vunpcklpd %ymm15, %ymm14, %ymm10
    vunpckhpd %ymm15, %ymm14, %ymm11
    vperm2f128 $0x20, %ymm10, %ymm8,  %ymm4   /* elem4 */
    vperm2f128 $0x20, %ymm11, %ymm9,  %ymm5   /* elem5 */
    vperm2f128 $0x31, %ymm10, %ymm8,  %ymm6   /* elem6 */
    vperm2f128 $0x31, %ymm11, %ymm9,  %ymm7   /* elem7 */

    /* ---- sorting network --------------------------------------------- */
    CMPV %ymm0, %ymm1, %ymm8, %ymm9
    CMPV %ymm2, %ymm3, %ymm8, %ymm9
    CMPV %ymm4, %ymm5, %ymm8, %ymm9
    CMPV %ymm6, %ymm7, %ymm8, %ymm9

    CMPV %ymm0, %ymm2, %ymm8, %ymm9
    CMPV %ymm1, %ymm3, %ymm8, %ymm9
    CMPV %ymm4, %ymm6, %ymm8, %ymm9
    CMPV %ymm5, %ymm7, %ymm8, %ymm9

    CMPV %ymm1, %ymm2, %ymm8, %ymm9
    CMPV %ymm5, %ymm6, %ymm8, %ymm9
    CMPV %ymm0, %ymm4, %ymm8, %ymm9
    CMPV %ymm3, %ymm7, %ymm8, %ymm9

    CMPV %ymm1, %ymm5, %ymm8, %ymm9
    CMPV %ymm2, %ymm6, %ymm8, %ymm9

    CMPV %ymm1, %ymm4, %ymm8, %ymm9
    CMPV %ymm3, %ymm6, %ymm8, %ymm9

    CMPV %ymm2, %ymm4, %ymm8, %ymm9
    CMPV %ymm3, %ymm5, %ymm8, %ymm9

    CMPV %ymm3, %ymm4, %ymm8, %ymm9

    /* ---- transpose back ----------------------------------------------- */
    vunpcklpd %ymm1, %ymm0, %ymm8
    vunpckhpd %ymm1, %ymm0, %ymm9
    vunpcklpd %ymm3, %ymm2, %ymm10
    vunpckhpd %ymm3, %ymm2, %ymm11
    vperm2f128 $0x20, %ymm10, %ymm8,  %ymm0   /* g0[0..3] */
    vperm2f128 $0x20, %ymm11, %ymm9,  %ymm1   /* g1[0..3] */
    vperm2f128 $0x31, %ymm10, %ymm8,  %ymm2   /* g2[0..3] */
    vperm2f128 $0x31, %ymm11, %ymm9,  %ymm3   /* g3[0..3] */

    vunpcklpd %ymm5, %ymm4, %ymm8
    vunpckhpd %ymm5, %ymm4, %ymm9
    vunpcklpd %ymm7, %ymm6, %ymm10
    vunpckhpd %ymm7, %ymm6, %ymm11
    vperm2f128 $0x20, %ymm10, %ymm8,  %ymm4   /* g0[4..7] */
    vperm2f128 $0x20, %ymm11, %ymm9,  %ymm5   /* g1[4..7] */
    vperm2f128 $0x31, %ymm10, %ymm8,  %ymm6   /* g2[4..7] */
    vperm2f128 $0x31, %ymm11, %ymm9,  %ymm7   /* g3[4..7] */

    vmovupd %ymm0,   0(%rsi)
    vmovupd %ymm4,  32(%rsi)
    vmovupd %ymm1,  64(%rsi)
    vmovupd %ymm5,  96(%rsi)
    vmovupd %ymm2, 128(%rsi)
    vmovupd %ymm6, 160(%rsi)
    vmovupd %ymm3, 192(%rsi)
    vmovupd %ymm7, 224(%rsi)

    addq    $256, %rsi
    decq    %rdx
    jnz     .Lblock

.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone

    .p2align 4
.Lgroup:
    movq     0(%rsi), %rax
    movq     8(%rsi), %rbx
    movq    16(%rsi), %rbp
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %r12

    CMPS %rax, %rbx, %r13
    CMPS %rbp, %r8,  %r13
    CMPS %r9,  %r10, %r13
    CMPS %r11, %r12, %r13

    CMPS %rax, %rbp, %r13
    CMPS %rbx, %r8,  %r13
    CMPS %r9,  %r11, %r13
    CMPS %r10, %r12, %r13

    CMPS %rbx, %rbp, %r13
    CMPS %r10, %r11, %r13
    CMPS %rax, %r9,  %r13
    CMPS %r8,  %r12, %r13

    CMPS %rbx, %r10, %r13
    CMPS %rbp, %r11, %r13

    CMPS %rbx, %r9,  %r13
    CMPS %r8,  %r11, %r13

    CMPS %rbp, %r9,  %r13
    CMPS %r8,  %r10, %r13

    CMPS %r8,  %r9,  %r13

    movq    %rax,  0(%rsi)
    movq    %rbx,  8(%rsi)
    movq    %rbp, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %r12, 56(%rsi)

    addq    $64, %rsi
    decq    %rcx
    jnz     .Lgroup

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
