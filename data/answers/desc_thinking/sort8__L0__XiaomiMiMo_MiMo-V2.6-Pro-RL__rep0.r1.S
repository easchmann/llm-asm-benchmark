/*
 * void sort8(long n, long *a)
 *
 * System V AMD64 ABI:  n in %rdi,  a in %rsi.
 * n is a positive multiple of 8.  The array is sorted in place in groups
 * of 8 longs by the 19-comparator network
 *     {0,1} {2,3} {4,5} {6,7}   {0,2} {1,3} {4,6} {5,7}
 *     {1,2} {5,6}               {0,4} {3,7}
 *     {1,5} {2,6}               {1,4} {3,6}
 *     {2,4} {3,5}               {3,4}
 *
 * Main loop: 4 groups of 8 (32 qwords = 256 bytes) at a time.  The 8 rows
 * of 4 groups are transposed so that each ymm register holds one rank of
 * the group for all 4 groups; the network is then run lane-wise (4 groups
 * in parallel), and the transpose is undone before storing.
 *
 *  rank -> register:  0->%ymm0  1->%ymm2  2->%ymm4  3->%ymm6
 *                     4->%ymm1  5->%ymm3  6->%ymm5  7->%ymm7
 *  scratch: %ymm8-%ymm11 (transposes), %ymm13 (compare mask),
 *           %ymm14 (min temporary), %ymm12,%ymm13,%ymm14,%ymm15 (stores)
 *
 * Tail: 0..3 remaining groups are done scalar.
 *   rank -> %rax %rbx %rcx %rdi %r8 %r9 %r10 %r11, scratch %r12
 */

        .text
        .globl  sort8
        .type   sort8, @function

/*
 * cvec x, y : lane-wise signed 64-bit compare-exchange of two vector regs:
 *             min -> x, max -> y.  Uses %ymm13 (mask) and %ymm14 (tmp).
 */
        .macro  cvec x, y
        vpcmpgtq     \y, \x, %ymm13            /* ymm13 = (x > y) ? -1 : 0 */
        vpblendvb    %ymm13, \y, \x, %ymm14    /* ymm14 = min(x, y)        */
        vpblendvb    %ymm13, \x, \y, \y        /* y     = max(x, y)        */
        vmovdqa      %ymm14, \x                /* x     = min(x, y)        */
        .endm

/*
 * csc x, y : scalar signed compare-exchange: min -> x, max -> y.
 * Uses %r12 as temporary.
 */
        .macro  csc x, y
        cmpq          \y, \x
        movq          \x, %r12
        cmovgq        \y, \x
        cmovgq        %r12, \y
        .endm

        .p2align 4
sort8:
        pushq   %rbx
        pushq   %r12

        movq    %rdi, %rdx                 /* groups = n / 8            */
        shrq    $3, %rdx
        movq    %rdx, %rcx
        shrq    $2, %rcx                   /* # of 4-group blocks       */
        andq    $3, %rdx                   /* remaining groups 0..3     */
        testq   %rcx, %rcx
        je      .Ltail

        .p2align 4
.Lblock:
        /* ---- load 4 groups: 8 rows of 4 qwords ------------------------ */
        vmovdqu   0(%rsi), %ymm0           /* g0[v0..v3]                 */
        vmovdqu  32(%rsi), %ymm1           /* g0[v4..v7]                 */
        vmovdqu  64(%rsi), %ymm2           /* g1[v0..v3]                 */
        vmovdqu  96(%rsi), %ymm3           /* g1[v4..v7]                 */
        vmovdqu 128(%rsi), %ymm4           /* g2[v0..v3]                 */
        vmovdqu 160(%rsi), %ymm5           /* g2[v4..v7]                 */
        vmovdqu 192(%rsi), %ymm6           /* g3[v0..v3]                 */
        vmovdqu 224(%rsi), %ymm7           /* g3[v4..v7]                 */

        /* ---- transpose: rank i of the 4 groups -> register Zi --------- */
        vunpcklpd   %ymm2, %ymm0, %ymm8    /* [g0v0,g1v0,g0v2,g1v2]      */
        vunpckhpd   %ymm2, %ymm0, %ymm9    /* [g0v1,g1v1,g0v3,g1v3]      */
        vunpcklpd   %ymm6, %ymm4, %ymm10   /* [g2v0,g3v0,g2v2,g3v2]      */
        vunpckhpd   %ymm6, %ymm4, %ymm11   /* [g2v1,g3v1,g2v3,g3v3]      */
        vperm2f128  $0x20, %ymm10, %ymm8, %ymm0   /* Z0 = rank 0         */
        vperm2f128  $0x31, %ymm10, %ymm8, %ymm4   /* Z2 = rank 2         */
        vperm2f128  $0x20, %ymm11, %ymm9, %ymm2   /* Z1 = rank 1         */
        vperm2f128  $0x31, %ymm11, %ymm9, %ymm6   /* Z3 = rank 3         */

        vunpcklpd   %ymm3, %ymm1, %ymm8    /* [g0v4,g1v4,g0v6,g1v6]      */
        vunpckhpd   %ymm3, %ymm1, %ymm9    /* [g0v5,g1v5,g0v7,g1v7]      */
        vunpcklpd   %ymm7, %ymm5, %ymm10   /* [g2v4,g3v4,g2v6,g3v6]      */
        vunpckhpd   %ymm7, %ymm5, %ymm11   /* [g2v5,g3v5,g2v7,g3v7]      */
        vperm2f128  $0x20, %ymm10, %ymm8, %ymm1   /* Z4 = rank 4         */
        vperm2f128  $0x31, %ymm10, %ymm8, %ymm5   /* Z6 = rank 6         */
        vperm2f128  $0x20, %ymm11, %ymm9, %ymm3   /* Z5 = rank 5         */
        vperm2f128  $0x31, %ymm11, %ymm9, %ymm7   /* Z7 = rank 7         */

        /* ---- 19 comparators (min to lower rank, max to higher) ------- */
        cvec    %ymm0, %ymm2                /* (0,1)                     */
        cvec    %ymm4, %ymm6                /* (2,3)                     */
        cvec    %ymm1, %ymm3                /* (4,5)                     */
        cvec    %ymm5, %ymm7                /* (6,7)                     */
        cvec    %ymm0, %ymm4                /* (0,2)                     */
        cvec    %ymm2, %ymm6                /* (1,3)                     */
        cvec    %ymm1, %ymm5                /* (4,6)                     */
        cvec    %ymm3, %ymm7                /* (5,7)                     */
        cvec    %ymm2, %ymm4                /* (1,2)                     */
        cvec    %ymm3, %ymm5                /* (5,6)                     */
        cvec    %ymm0, %ymm1                /* (0,4)                     */
        cvec    %ymm6, %ymm7                /* (3,7)                     */
        cvec    %ymm2, %ymm3                /* (1,5)                     */
        cvec    %ymm4, %ymm5                /* (2,6)                     */
        cvec    %ymm2, %ymm1                /* (1,4)                     */
        cvec    %ymm6, %ymm5                /* (3,6)                     */
        cvec    %ymm4, %ymm1                /* (2,4)                     */
        cvec    %ymm6, %ymm3                /* (3,5)                     */
        cvec    %ymm6, %ymm1                /* (3,4)                     */

        /* ---- transpose back: ranks 0..3 → rows of the groups --------- */
        vunpcklpd   %ymm2, %ymm0, %ymm8    /* [g0v0,g0v1,g2v0,g2v1]      */
        vunpckhpd   %ymm2, %ymm0, %ymm9    /* [g1v0,g1v1,g3v0,g3v1]      */
        vunpcklpd   %ymm6, %ymm4, %ymm10   /* [g0v2,g0v3,g2v2,g2v3]      */
        vunpckhpd   %ymm6, %ymm4, %ymm11   /* [g1v2,g1v3,g3v2,g3v3]      */
        vperm2f128  $0x20, %ymm10, %ymm8, %ymm12  /* g0[v0..v3]         */
        vperm2f128  $0x20, %ymm11, %ymm9, %ymm14  /* g1[v0..v3]         */
        vperm2f128  $0x31, %ymm10, %ymm8, %ymm13  /* g2[v0..v3]         */
        vperm2f128  $0x31, %ymm11, %ymm9, %ymm15  /* g3[v0..v3]         */
        vmovdqu     %ymm12,   0(%rsi)
        vmovdqu     %ymm14,  64(%rsi)
        vmovdqu     %ymm13, 128(%rsi)
        vmovdqu     %ymm15, 192(%rsi)

        /* ---- transpose back: ranks 4..7 → rows of the groups --------- */
        vunpcklpd   %ymm3, %ymm1, %ymm8    /* [g0v4,g0v5,g2v4,g2v5]      */
        vunpckhpd   %ymm3, %ymm1, %ymm9    /* [g1v4,g1v5,g3v4,g3v5]      */
        vunpcklpd   %ymm7, %ymm5, %ymm10   /* [g0v6,g0v7,g2v6,g2v7]      */
        vunpckhpd   %ymm7, %ymm5, %ymm11   /* [g1v6,g1v7,g3v6,g3v7]      */
        vperm2f128  $0x20, %ymm10, %ymm8, %ymm12  /* g0[v4..v7]         */
        vperm2f128  $0x20, %ymm11, %ymm9, %ymm14  /* g1[v4..v7]         */
        vperm2f128  $0x31, %ymm10, %ymm8, %ymm13  /* g2[v4..v7]         */
        vperm2f128  $0x31, %ymm11, %ymm9, %ymm15  /* g3[v4..v7]         */
        vmovdqu     %ymm12,  32(%rsi)
        vmovdqu     %ymm14,  96(%rsi)
        vmovdqu     %ymm13, 160(%rsi)
        vmovdqu     %ymm15, 224(%rsi)

        addq    $256, %rsi                 /* 4 groups * 8 * 8 bytes     */
        decq    %rcx
        jnz     .Lblock

        .p2align 4
.Ltail:
        /* ---- 0..3 groups left: scalar network ------------------------- */
        testq   %rdx, %rdx
        je      .Ldone

        .p2align 4
.Lgroup:
        movq    0(%rsi),  %rax             /* rank 0                     */
        movq    8(%rsi),  %rbx             /* rank 1                     */
        movq   16(%rsi),  %rcx             /* rank 2                     */
        movq   24(%rsi),  %rdi             /* rank 3                     */
        movq   32(%rsi),  %r8              /* rank 4                     */
        movq   40(%rsi),  %r9              /* rank 5                     */
        movq   48(%rsi),  %r10             /* rank 6                     */
        movq   56(%rsi),  %r11             /* rank 7                     */

        csc     %rax, %rbx                 /* (0,1)                      */
        csc     %rcx, %rdi                 /* (2,3)                      */
        csc     %r8,  %r9                  /* (4,5)                      */
        csc     %r10, %r11                 /* (6,7)                      */
        csc     %rax, %rcx                 /* (0,2)                      */
        csc     %rbx, %rdi                 /* (1,3)                      */
        csc     %r8,  %r10                 /* (4,6)                      */
        csc     %r9,  %r11                 /* (5,7)                      */
        csc     %rbx, %rcx                 /* (1,2)                      */
        csc     %r9,  %r10                 /* (5,6)                      */
        csc     %rax, %r8                  /* (0,4)                      */
        csc     %rdi, %r11                 /* (3,7)                      */
        csc     %rbx, %r9                  /* (1,5)                      */
        csc     %rcx, %r10                 /* (2,6)                      */
        csc     %rbx, %r8                  /* (1,4)                      */
        csc     %rdi, %r10                 /* (3,6)                      */
        csc     %rcx, %r8                  /* (2,4)                      */
        csc     %rdi, %r9                  /* (3,5)                      */
        csc     %rdi, %r8                  /* (3,4)                      */

        movq    %rax,   0(%rsi)
        movq    %rbx,   8(%rsi)
        movq    %rcx,  16(%rsi)
        movq    %rdi,  24(%rsi)
        movq    %r8,   32(%rsi)
        movq    %r9,   40(%rsi)
        movq    %r10,  48(%rsi)
        movq    %r11,  56(%rsi)

        addq    $64, %rsi
        decq    %rdx
        jnz     .Lgroup

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
