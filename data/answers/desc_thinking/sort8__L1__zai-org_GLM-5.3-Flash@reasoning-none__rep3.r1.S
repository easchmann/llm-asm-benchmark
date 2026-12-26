/*
 * sort8.S  --  GNU as (AT&T syntax), x86-64 System V Linux
 *
 * void sort8(long n, long *a);
 *     %rdi = n  (positive multiple of 8)
 *     %rsi = a  (array of n longs)
 *
 * Sorts each group of 8 consecutive longs a[8g..8g+7] into ascending order.
 *
 * Method (4 groups per iteration with AVX2):
 *   1. load the 8 group-halves (32 longs / 256 bytes),
 *   2. transpose registers so that %ymm_i holds element i of all 4 groups,
 *   3. run the 19-comparator Batcher odd-even-mergesort network on the 8
 *      registers (handled per lane, so all 4 groups are sorted at once),
 *   4. transpose back and store.
 * Groups beyond a multiple of 4 are handled by one extra "closing" chunk
 * that sorts the final 4 groups; overlapping groups may be sorted twice,
 * which is harmless, and every group is covered by at least one chunk.
 * Arrays shorter than 32 longs use a scalar cmov version of the same
 * network.  Uses AVX/AVX2 only (no AVX-512), no calls, no constants.
 */

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 5

/* CE a, b : compare/exchange element-column %ymm\a with %ymm\b.
   Afterwards column \a holds the pairwise minima, \b the maxima.
     m   = (a > b)          (VPCMPGTQ, per 64-bit lane, all-ones if true)
     sel = m & (a ^ b)
     a'  = a ^ sel = min ;  b' = b ^ sel = max
   (VEX 3-operand AT&T order used below: src2, src1, dst) */
.macro CE a, b
    vpcmpgtq %ymm\b, %ymm\a, %ymm8
    vpxor    %ymm\b, %ymm\a, %ymm9
    vpand    %ymm8, %ymm9, %ymm9
    vpxor    %ymm9, %ymm\a, %ymm\a
    vpxor    %ymm9, %ymm\b, %ymm\b
.endm

/* SCE x, y : scalar compare/exchange, guarantees *x <= *y (signed). */
.macro SCE x, y
    mov    \x, %r12
    cmp    \y, \x
    cmovg  \y, \x
    cmovg  %r12, \y
.endm

/* CHUNK : sort the 4 consecutive groups (256 bytes) starting at %r10.
   Clobbers ymm0..ymm15; %r10 unchanged. */
.macro CHUNK
    vmovdqu     0(%r10), %ymm0          /* group0 elems 0..3 */
    vmovdqu    32(%r10), %ymm1          /* group0 elems 4..7 */
    vmovdqu    64(%r10), %ymm2          /* group1 elems 0..3 */
    vmovdqu    96(%r10), %ymm3          /* group1 elems 4..7 */
    vmovdqu   128(%r10), %ymm4          /* group2 elems 0..3 */
    vmovdqu   160(%r10), %ymm5          /* group2 elems 4..7 */
    vmovdqu   192(%r10), %ymm6          /* group3 elems 0..3 */
    vmovdqu   224(%r10), %ymm7          /* group3 elems 4..7 */

    /* transpose: group-slices -> element-columns */
    vpunpcklqdq %ymm2, %ymm0, %ymm8      /* [g0e0,g1e0,g0e2,g1e2] */
    vpunpckhqdq %ymm2, %ymm0, %ymm9      /* [g0e1,g1e1,g0e3,g1e3] */
    vpunpcklqdq %ymm6, %ymm4, %ymm10
    vpunpckhqdq %ymm6, %ymm4, %ymm11
    vpunpcklqdq %ymm3, %ymm1, %ymm12
    vpunpckhqdq %ymm3, %ymm1, %ymm13
    vpunpcklqdq %ymm7, %ymm5, %ymm14
    vpunpckhqdq %ymm7, %ymm5, %ymm15
    vperm2i128 $0x20, %ymm10, %ymm8, %ymm0   /* column 0 = e0 of g0..g3 */
    vperm2i128 $0x31, %ymm10, %ymm8, %ymm2   /* column 2 */
    vperm2i128 $0x20, %ymm11, %ymm9, %ymm1   /* column 1 */
    vperm2i128 $0x31, %ymm11, %ymm9, %ymm3   /* column 3 */
    vperm2i128 $0x20, %ymm14, %ymm12, %ymm4  /* column 4 */
    vperm2i128 $0x31, %ymm14, %ymm12, %ymm6  /* column 6 */
    vperm2i128 $0x20, %ymm15, %ymm13, %ymm5  /* column 5 */
    vperm2i128 $0x31, %ymm15, %ymm13, %ymm7  /* column 7 */

    /* Batcher odd-even mergesort for 8 elements:
       sort lower half, sort upper half, odd-even merge */
    CE 0, 1
    CE 2, 3
    CE 0, 2
    CE 1, 3
    CE 1, 2
    CE 4, 5
    CE 6, 7
    CE 4, 6
    CE 5, 7
    CE 5, 6
    CE 0, 4
    CE 2, 6
    CE 2, 4
    CE 1, 5
    CE 3, 7
    CE 3, 5
    CE 1, 2
    CE 3, 4
    CE 5, 6

    /* transpose back: columns -> group-slices, and store */
    vperm2i128 $0x20, %ymm2, %ymm0, %ymm8    /* [g0e0,g1e0,g0e2,g1e2] */
    vperm2i128 $0x20, %ymm3, %ymm1, %ymm9    /* [g0e1,g1e1,g0e3,g1e3] */
    vpunpckhqdq %ymm9, %ymm8, %ymm10         /* group1 elems 0..3 */
    vpunpcklqdq %ymm9, %ymm8, %ymm8          /* group0 elems 0..3 */
    vmovdqu    %ymm8,   0(%r10)
    vmovdqu    %ymm10, 64(%r10)

    vperm2i128 $0x20, %ymm6, %ymm4, %ymm9    /* [g0e4,g1e4,g0e6,g1e6] */
    vperm2i128 $0x20, %ymm7, %ymm5, %ymm10   /* [g0e5,g1e5,g0e7,g1e7] */
    vpunpckhqdq %ymm10, %ymm9, %ymm11        /* group1 elems 4..7 */
    vpunpcklqdq %ymm10, %ymm9, %ymm9         /* group0 elems 4..7 */
    vmovdqu    %ymm9,  32(%r10)
    vmovdqu    %ymm11, 96(%r10)

    vperm2i128 $0x31, %ymm2, %ymm0, %ymm8    /* [g2e0,g3e0,g2e2,g3e2] */
    vperm2i128 $0x31, %ymm3, %ymm1, %ymm9    /* [g2e1,g3e1,g2e3,g3e3] */
    vpunpckhqdq %ymm9, %ymm8, %ymm10         /* group3 elems 0..3 */
    vpunpcklqdq %ymm9, %ymm8, %ymm8          /* group2 elems 0..3 */
    vmovdqu    %ymm8, 128(%r10)
    vmovdqu    %ymm10, 192(%r10)

    vperm2i128 $0x31, %ymm6, %ymm4, %ymm9    /* [g2e4,g3e4,g2e6,g3e6] */
    vperm2i128 $0x31, %ymm7, %ymm5, %ymm10   /* [g2e5,g3e5,g2e7,g3e7] */
    vpunpckhqdq %ymm10, %ymm9, %ymm11        /* group3 elems 4..7 */
    vpunpcklqdq %ymm10, %ymm9, %ymm9         /* group2 elems 4..7 */
    vmovdqu    %ymm9, 160(%r10)
    vmovdqu    %ymm11, 224(%r10)
.endm

sort8:
    mov    %rdi, %rax
    shr    $3, %rax              /* number of 8-long groups, G = n/8 */
    cmp    $4, %rax
    jl     .Lsmall               /* fewer than 32 longs -> scalar path */

    mov    %rax, %rcx
    shr    $2, %rcx              /* full 4-group chunks              */
    mov    %rax, %r9
    and    $3, %r9               /* leftover groups (0..3)           */
    jz     .Lmain

    /*
     * Closing chunk: sort the last 4 groups (groups G-4 .. G-1), always
     * inside the array.  It overlaps the final full chunks only in groups
     * that were already sorted; re-sorting a sorted group changes nothing,
     * and every group is sorted by at least one chunk (chunk order is
     * irrelevant since groups are sorted independently).
     */
    mov    %rax, %r10
    shl    $6, %r10              /* 64*G                             */
    add    %rsi, %r10
    sub    $256, %r10            /* = a + 64*(G-4)                   */
    CHUNK

.Lmain:
    mov    %rsi, %r10
.Lloop:
    CHUNK
    add    $256, %r10
    dec    %rcx
    jnz    .Lloop
    vzeroupper
    ret

/* Scalar fallback for G in {1,2,3}: same network on GP registers. */
.Lsmall:
    push   %r12                  /* scratch for compare/exchange */
    push   %r13                  /* group counter                */
    mov    %rax, %r13
.Lsloop:
    mov     0(%rsi), %rax        /* e0..e7 -> rax,rcx,rdx,rdi,r8..r11 */
    mov     8(%rsi), %rcx
    mov    16(%rsi), %rdx
    mov    24(%rsi), %rdi
    mov    32(%rsi), %r8
    mov    40(%rsi), %r9
    mov    48(%rsi), %r10
    mov    56(%rsi), %r11
    SCE %rax, %rcx               /* (0,1) */
    SCE %rdx, %rdi               /* (2,3) */
    SCE %rax, %rdx               /* (0,2) */
    SCE %rcx, %rdi               /* (1,3) */
    SCE %rcx, %rdx               /* (1,2) */
    SCE %r8, %r9                 /* (4,5) */
    SCE %r10, %r11               /* (6,7) */
    SCE %r8, %r10                /* (4,6) */
    SCE %r9, %r11                /* (5,7) */
    SCE %r9, %r10                /* (5,6) */
    SCE %rax, %r8                /* (0,4) */
    SCE %rdx, %r10               /* (2,6) */
    SCE %rdx, %r8                /* (2,4) */
    SCE %rcx, %r9                /* (1,5) */
    SCE %rdi, %r11               /* (3,7) */
    SCE %rdi, %r9                /* (3,5) */
    SCE %rcx, %rdx               /* (1,2) */
    SCE %rdi, %r8                /* (3,4) */
    SCE %r9, %r10                /* (5,6) */
    mov    %rax,   0(%rsi)
    mov    %rcx,   8(%rsi)
    mov    %rdx,  16(%rsi)
    mov    %rdi,  24(%rsi)
    mov    %r8,   32(%rsi)
    mov    %r9,   40(%rsi)
    mov    %r10,  48(%rsi)
    mov    %r11,  56(%rsi)
    add    $64, %rsi
    dec    %r13
    jnz    .Lsloop
    pop    %r13
    pop    %r12
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
