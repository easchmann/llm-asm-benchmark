/*
 * void sort8(long n, long *a);
 *
 * In-place sorting network (19 comparators) applied to every group of 8
 * longs of a[]; n is assumed to be a positive multiple of 8 (any other n
 * is also handled safely: only complete groups are touched).
 *
 *   groups of 8 are processed 4 at a time (32 longs = 256 bytes) with AVX2:
 *   the 32 qwords are loaded and transposed so that ymm k holds
 *   v[0][k], v[1][k], v[2][k], v[3][k]; then every comparator is a single
 *   signed 64-bit min/max on 4 lanes, and the inverse transpose stores the
 *   data back.  0, 1, 2 or 3 remaining groups are done with a branchless
 *   scalar version of the same network.
 *
 * System V AMD64: %rdi = n, %rsi = a.  Only caller-saved registers
 * (%rax,%rcx,%rdx,%rsi,%rdi,%r8,%r9,%r10 and %ymm0..%ymm15) are used, so
 * nothing has to be saved and no stack frame is created.
 *
 * Uses AVX2 only (no AVX-512).
 */

        .text

/* comparator (i,j): min -> v[i], max -> v[j], 4 groups in parallel */
        .macro  vswap   i, j
        vpxor     %ymm\j, %ymm\i, %ymm8      /* ymm8 = A ^ B                */
        vpcmpgtq  %ymm\j, %ymm\i, %ymm9      /* ymm9 = (A > B) ? -1 : 0     */
        vpand     %ymm9, %ymm8, %ymm8        /* ymm8 = (A^B) & mask         */
        vpxor     %ymm8, %ymm\i, %ymm\i      /* min -> row i                */
        vpxor     %ymm8, %ymm\j, %ymm\j      /* max -> row j                */
        .endm

/* comparator (i,j), scalar: min -> p[i], max -> p[j], offsets in bytes */
        .macro  sswap   i, j
        movq      \i(%rdx), %rcx             /* A = p[i]                    */
        movq      \j(%rdx), %r9              /* B = p[j]                    */
        cmpq      %r9, %rcx                  /* flags for A - B             */
        movq      %r9, %r10
        cmovgq    %rcx, %r10                 /* A > B ? max = A : B         */
        cmovgq    %r9, %rcx                  /* A > B ? min = B : A         */
        movq      %rcx, \i(%rdx)
        movq      %r10, \j(%rdx)
        .endm


        .globl  sort8
        .type   sort8, @function
sort8:
        testq   %rdi, %rdi
        jle     .Lexit                      /* n <= 0: nothing to do       */

        movq    %rsi, %rdx                  /* %rdx = p (running pointer)  */
        movq    %rdi, %rax
        shrq    $5, %rax                    /* batches = n / 32            */
        shlq    $8, %rax                    /* batches * 256 bytes         */
        addq    %rsi, %rax                  /* %rax = vec_end              */

        movq    %rdi, %r8
        shrq    $3, %r8                     /* groups  = n / 8             */
        shlq    $6, %r8                     /* groups * 64 bytes           */
        addq    %rsi, %r8                   /* %r8 = end                   */

        .p2align 4
.Lvec:
        cmpq    %rax, %rdx
        jae     .Ltail

        /* ---- load 4 groups = 32 longs -------------------------------- */

        vmovdqu  0x00(%rdx), %ymm8          /* g0[0..3]                    */
        vmovdqu  0x20(%rdx), %ymm9          /* g0[4..7]                    */
        vmovdqu  0x40(%rdx), %ymm10         /* g1[0..3]                    */
        vmovdqu  0x60(%rdx), %ymm11         /* g1[4..7]                    */
        vmovdqu  0x80(%rdx), %ymm12         /* g2[0..3]                    */
        vmovdqu  0xa0(%rdx), %ymm13         /* g2[4..7]                    */
        vmovdqu  0xc0(%rdx), %ymm14         /* g3[0..3]                    */
        vmovdqu  0xe0(%rdx), %ymm15         /* g3[4..7]                    */

        /* ---- forward transpose:  ymm k = [g0[k], g1[k], g2[k], g3[k]] */

        /* rows 0..3 */
        vpunpcklqdq %ymm10, %ymm8,  %ymm4   /* [a0 b0 a2 b2]               */
        vpunpckhqdq %ymm10, %ymm8,  %ymm5   /* [a1 b1 a3 b3]               */
        vpunpcklqdq %ymm14, %ymm12, %ymm6   /* [c0 d0 c2 d2]               */
        vpunpckhqdq %ymm14, %ymm12, %ymm7   /* [c1 d1 c3 d3]               */
        vperm2i128  $0x20, %ymm6, %ymm4, %ymm0   /* row0 = [a0 b0 c0 d0]   */
        vperm2i128  $0x20, %ymm7, %ymm5, %ymm1   /* row1 = [a1 b1 c1 d1]   */
        vperm2i128  $0x31, %ymm6, %ymm4, %ymm2   /* row2 = [a2 b2 c2 d2]   */
        vperm2i128  $0x31, %ymm7, %ymm5, %ymm3   /* row3 = [a3 b3 c3 d3]   */

        /* rows 4..7 */
        vpunpcklqdq %ymm11, %ymm9,  %ymm8   /* [a4 b4 a6 b6]               */
        vpunpckhqdq %ymm11, %ymm9,  %ymm10  /* [a5 b5 a7 b7]               */
        vpunpcklqdq %ymm15, %ymm13, %ymm12  /* [c4 d4 c6 d6]               */
        vpunpckhqdq %ymm15, %ymm13, %ymm14  /* [c5 d5 c7 d7]               */
        vperm2i128  $0x20, %ymm12, %ymm8,  %ymm4  /* row4 = [a4 b4 c4 d4]  */
        vperm2i128  $0x20, %ymm14, %ymm10, %ymm5  /* row5 = [a5 b5 c5 d5]  */
        vperm2i128  $0x31, %ymm12, %ymm8,  %ymm6  /* row6 = [a6 b6 c6 d6]  */
        vperm2i128  $0x31, %ymm14, %ymm10, %ymm7  /* row7 = [a7 b7 c7 d7]  */

        /* ---- 19 compare-exchange network ----------------------------- */

        vswap 0, 1
        vswap 2, 3
        vswap 4, 5
        vswap 6, 7
        vswap 0, 2
        vswap 1, 3
        vswap 4, 6
        vswap 5, 7
        vswap 1, 2
        vswap 5, 6
        vswap 0, 4
        vswap 3, 7
        vswap 1, 5
        vswap 2, 6
        vswap 1, 4
        vswap 3, 6
        vswap 2, 4
        vswap 3, 5
        vswap 3, 4

        /* ---- inverse transpose + stores (rows 0..3) ------------------ */

        vpunpcklqdq %ymm1, %ymm0, %ymm8        /* [a0 a1 c0 c1]            */
        vpunpckhqdq %ymm1, %ymm0, %ymm9        /* [b0 b1 d0 d1]            */
        vpunpcklqdq %ymm3, %ymm2, %ymm10       /* [a2 a3 c2 c3]            */
        vpunpckhqdq %ymm3, %ymm2, %ymm11       /* [b2 b3 d2 d3]            */
        vperm2i128  $0x20, %ymm10, %ymm8, %ymm12   /* g0[0..3]             */
        vperm2i128  $0x31, %ymm10, %ymm8, %ymm13   /* g2[0..3]             */
        vperm2i128  $0x20, %ymm11, %ymm9, %ymm14   /* g1[0..3]             */
        vperm2i128  $0x31, %ymm11, %ymm9, %ymm15   /* g3[0..3]             */
        vmovdqu %ymm12, 0x00(%rdx)
        vmovdqu %ymm14, 0x40(%rdx)
        vmovdqu %ymm13, 0x80(%rdx)
        vmovdqu %ymm15, 0xc0(%rdx)

        /* ---- inverse transpose + stores (rows 4..7) ------------------ */

        vpunpcklqdq %ymm5, %ymm4, %ymm8        /* [a4 a5 c4 c5]            */
        vpunpckhqdq %ymm5, %ymm4, %ymm9        /* [b4 b5 d4 d5]            */
        vpunpcklqdq %ymm7, %ymm6, %ymm10       /* [a6 a7 c6 c7]            */
        vpunpckhqdq %ymm7, %ymm6, %ymm11       /* [b6 b7 d6 d7]            */
        vperm2i128  $0x20, %ymm10, %ymm8, %ymm12   /* g0[4..7]             */
        vperm2i128  $0x31, %ymm10, %ymm8, %ymm13   /* g2[4..7]             */
        vperm2i128  $0x20, %ymm11, %ymm9, %ymm14   /* g1[4..7]             */
        vperm2i128  $0x31, %ymm11, %ymm9, %ymm15   /* g3[4..7]             */
        vmovdqu %ymm12, 0x20(%rdx)
        vmovdqu %ymm14, 0x60(%rdx)
        vmovdqu %ymm13, 0xa0(%rdx)
        vmovdqu %ymm15, 0xe0(%rdx)

        addq    $256, %rdx
        jmp     .Lvec

        /* ---- tail: at most 3 remaining groups of 8, scalar ---------- */

        .p2align 4
.Ltail:
        cmpq    %r8, %rdx
        jae     .Lexit

        sswap  0,   8
        sswap 16,  24
        sswap 32,  40
        sswap 48,  56
        sswap  0,  16
        sswap  8,  24
        sswap 32,  48
        sswap 40,  56
        sswap  8,  16
        sswap 40,  48
        sswap  0,  32
        sswap 24,  56
        sswap  8,  40
        sswap 16,  48
        sswap  8,  32
        sswap 24,  48
        sswap 16,  32
        sswap 24,  40
        sswap 24,  32

        addq    $64, %rdx
        jmp     .Ltail

.Lexit:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
