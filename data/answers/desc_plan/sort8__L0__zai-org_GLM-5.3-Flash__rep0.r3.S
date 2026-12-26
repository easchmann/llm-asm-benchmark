/* void sort8(long n, long *a)
 *
 * Sorts a[0..n-1] in place, grouping elements in blocks of 8 and applying
 * the 19-comparator Bose-Nelson sorting network to each block.
 *
 * System V arguments: %rdi = n (element count), %rsi = a (pointer).
 *
 * Strategy:
 *  - n is a positive multiple of 8, so the array is a whole number of groups.
 *  - Main work: AVX2. Process 4 groups (32 elements = 256 bytes) per iteration.
 *    Load the 4 groups, transpose so that each YMM register holds one fixed
 *    array position across the 4 groups (64-bit lane k = group k), then all 19
 *    comparators become pure lane-wise compare-exchanges (vpcmpgtq + xor-mux).
 *    Transpose back and store.
 *  - Remainder (0..3 groups when n mod 32 != 0): scalar loop with the same 19
 *    comparators using cmp/cmovg. No masks, no partial vectors, no over-read.
 *
 * GNU as, AT&T syntax, System V x86-64. No calls, no rodata. */

    .text
    .p2align 4

/* Lane-wise conditional swap of two whole YMM regs (\a and \b):
 * mask = (signed) \a greater than \b per 64-bit lane; xor-mux swaps exactly
 * those lanes. Uses %ymm0/%ymm1 as scratch. */
    .macro CX a, b
    vpcmpgtq \b, \a, %ymm0
    vpxor    \b, \a, %ymm1          /* d = \a ^ \b */
    vpand    %ymm1, %ymm0, %ymm0    /* m = mask & d */
    vpxor    %ymm0, \a, \a          /* \a ^= m  -> min */
    vpxor    %ymm0, \b, \b          /* \b ^= m  -> max */
    .endm

/* Scalar conditional swap of two GPRs (signed 64-bit):
 * when \a greater than \b, then \a gets \b (min) and \b gets old \a (max). */
    .macro SC a, b
    mov    \a, %rax
    cmp    \b, \a
    cmovg  \b, \a
    cmovg  %rax, \b
    .endm

    .globl sort8
    .type sort8, @function
sort8:
    push %r12
    push %r13
    push %r14
    push %r15

    /* %rdi = n, %rsi = a */
    mov  %rdi, %rcx
    shr  $5, %rcx                   /* rcx = number of 4-group tiles (n >> 5) */
    mov  %rdi, %rdx
    shr  $3, %rdx
    and  $3, %rdx                   /* rdx = leftover groups, 0..3 */
    mov  %rsi, %rax                 /* rax = running tile base (bytes) */
    test %rcx, %rcx
    je   .Lscalar

    /* ---- main AVX2 loop over tiles of 4 groups ---------------------------
       Tile t occupies bytes [rax, rax+256): group k at rax+64*k, element p
       at +8p within the group. Position vectors (lane k of T_i = element i
       of group k):
         T0=%ymm12 T1=%ymm13 T2=%ymm14 T3=%ymm15
         T4=%ymm8  T5=%ymm9  T6=%ymm10 T7=%ymm11
         temps: %ymm0 (compare mask), %ymm1 (xor scratch) */
.Ltile:
    vmovdqu    (%rax), %ymm0        /* group0 elements 0..3 */
    vmovdqu   64(%rax), %ymm1       /* group1 elements 0..3 */
    vmovdqu  128(%rax), %ymm2       /* group2 elements 0..3 */
    vmovdqu  192(%rax), %ymm3       /* group3 elements 0..3 */
    vmovdqu   32(%rax), %ymm4       /* group0 elements 4..7 */
    vmovdqu   96(%rax), %ymm5       /* group1 elements 4..7 */
    vmovdqu  160(%rax), %ymm6       /* group2 elements 4..7 */
    vmovdqu  224(%rax), %ymm7       /* group3 elements 4..7 */

    /* transpose low halves (elements 0..3) into %ymm12..%ymm15 */
    vpunpcklqdq %ymm1, %ymm0, %ymm8
    vpunpckhqdq %ymm1, %ymm0, %ymm9
    vpunpcklqdq %ymm3, %ymm2, %ymm10
    vpunpckhqdq %ymm3, %ymm2, %ymm11
    vperm2i128 $0x20, %ymm10, %ymm8, %ymm12   /* T0: element 0 of g0..g3 */
    vperm2i128 $0x20, %ymm11, %ymm9, %ymm13   /* T1 */
    vperm2i128 $0x31, %ymm10, %ymm8, %ymm14   /* T2 */
    vperm2i128 $0x31, %ymm11, %ymm9, %ymm15   /* T3 */

    /* transpose high halves (elements 4..7) into %ymm8..%ymm11 */
    vpunpcklqdq %ymm5, %ymm4, %ymm0
    vpunpckhqdq %ymm5, %ymm4, %ymm1
    vpunpcklqdq %ymm7, %ymm6, %ymm2
    vpunpckhqdq %ymm7, %ymm6, %ymm3
    vperm2i128 $0x20, %ymm2, %ymm0, %ymm8     /* T4: element 4 of g0..g3 */
    vperm2i128 $0x20, %ymm3, %ymm1, %ymm9     /* T5 */
    vperm2i128 $0x31, %ymm2, %ymm0, %ymm10    /* T6 */
    vperm2i128 $0x31, %ymm3, %ymm1, %ymm11    /* T7 */

    /* ---- the 19 comparators, in NET order -------------------------------- */
    CX %ymm12, %ymm13     /* (0,1) */
    CX %ymm14, %ymm15     /* (2,3) */
    CX %ymm8,  %ymm9      /* (4,5) */
    CX %ymm10, %ymm11     /* (6,7) */
    CX %ymm12, %ymm14     /* (0,2) */
    CX %ymm13, %ymm15     /* (1,3) */
    CX %ymm8,  %ymm10     /* (4,6) */
    CX %ymm9,  %ymm11     /* (5,7) */
    CX %ymm13, %ymm14     /* (1,2) */
    CX %ymm9,  %ymm10     /* (5,6) */
    CX %ymm12, %ymm8      /* (0,4) */
    CX %ymm15, %ymm11     /* (3,7) */
    CX %ymm13, %ymm9      /* (1,5) */
    CX %ymm14, %ymm10     /* (2,6) */
    CX %ymm13, %ymm8      /* (1,4) */
    CX %ymm15, %ymm10     /* (3,6) */
    CX %ymm14, %ymm8      /* (2,4) */
    CX %ymm15, %ymm9      /* (3,5) */
    CX %ymm15, %ymm8      /* (3,4) */

    /* ---- un-transpose low halves and store -------------------------------- */
    vpunpcklqdq %ymm13, %ymm12, %ymm0
    vpunpckhqdq %ymm13, %ymm12, %ymm1
    vpunpcklqdq %ymm15, %ymm14, %ymm2
    vpunpckhqdq %ymm15, %ymm14, %ymm3
    vperm2i128 $0x20, %ymm2, %ymm0, %ymm4     /* group0 elements 0..3 */
    vperm2i128 $0x31, %ymm2, %ymm0, %ymm5     /* group2 elements 0..3 */
    vperm2i128 $0x20, %ymm3, %ymm1, %ymm6     /* group1 elements 0..3 */
    vperm2i128 $0x31, %ymm3, %ymm1, %ymm7     /* group3 elements 0..3 */
    vmovdqu %ymm4,   (%rax)
    vmovdqu %ymm6,  64(%rax)
    vmovdqu %ymm5, 128(%rax)
    vmovdqu %ymm7, 192(%rax)

    /* ---- un-transpose high halves and store -------------------------------- */
    vpunpcklqdq %ymm9,  %ymm8,  %ymm0
    vpunpckhqdq %ymm9,  %ymm8,  %ymm1
    vpunpcklqdq %ymm11, %ymm10, %ymm2
    vpunpckhqdq %ymm11, %ymm10, %ymm3
    vperm2i128 $0x20, %ymm2, %ymm0, %ymm4     /* group0 elements 4..7 */
    vperm2i128 $0x31, %ymm2, %ymm0, %ymm5     /* group2 elements 4..7 */
    vperm2i128 $0x20, %ymm3, %ymm1, %ymm6     /* group1 elements 4..7 */
    vperm2i128 $0x31, %ymm3, %ymm1, %ymm7     /* group3 elements 4..7 */
    vmovdqu %ymm4,  32(%rax)
    vmovdqu %ymm6,  96(%rax)
    vmovdqu %ymm5, 160(%rax)
    vmovdqu %ymm7, 224(%rax)

    add  $256, %rax
    dec  %rcx
    jnz  .Ltile

    /* ---- scalar tail for the remaining 0..3 groups ------------------------
       rax = a + 256*(n>>5): first leftover group (the tile loop's add runs
       before its dec/jnz even on the final iteration). */
.Lscalar:
    mov  %rax, %rdi                   /* rdi = current tail group pointer */
    test %rdx, %rdx
    je   .Ldone

.Ltail:
    /* r8..r15 = v[0]..v[7] */
    mov  0(%rdi), %r8
    mov  8(%rdi), %r9
    mov 16(%rdi), %r10
    mov 24(%rdi), %r11
    mov 32(%rdi), %r12
    mov 40(%rdi), %r13
    mov 48(%rdi), %r14
    mov 56(%rdi), %r15

    SC %r8,  %r9         /* (0,1) */
    SC %r10, %r11        /* (2,3) */
    SC %r12, %r13        /* (4,5) */
    SC %r14, %r15        /* (6,7) */
    SC %r8,  %r10        /* (0,2) */
    SC %r9,  %r11        /* (1,3) */
    SC %r12, %r14        /* (4,6) */
    SC %r13, %r15        /* (5,7) */
    SC %r9,  %r10        /* (1,2) */
    SC %r13, %r14        /* (5,6) */
    SC %r8,  %r12        /* (0,4) */
    SC %r11, %r15        /* (3,7) */
    SC %r9,  %r13        /* (1,5) */
    SC %r10, %r14        /* (2,6) */
    SC %r9,  %r12        /* (1,4) */
    SC %r11, %r14        /* (3,6) */
    SC %r10, %r12        /* (2,4) */
    SC %r11, %r13        /* (3,5) */
    SC %r11, %r12        /* (3,4) */

    mov  %r8,   0(%rdi)
    mov  %r9,   8(%rdi)
    mov  %r10, 16(%rdi)
    mov  %r11, 24(%rdi)
    mov  %r12, 32(%rdi)
    mov  %r13, 40(%rdi)
    mov  %r14, 48(%rdi)
    mov  %r15, 56(%rdi)

    add  $64, %rdi
    dec  %rdx
    jnz  .Ltail

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    ret

    .size sort8, .-sort8
