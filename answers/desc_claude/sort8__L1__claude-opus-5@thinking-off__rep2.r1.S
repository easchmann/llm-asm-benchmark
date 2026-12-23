/* call-id: 529823 */
    .text
    .globl  sort8
    .type   sort8, @function

/* ---------------------------------------------------------------
   void sort8(long n, long *a)

   Sorts each consecutive group of 8 longs into ascending order.
   n is a positive multiple of 8.

   Strategy:
     * Main loop handles 4 groups (32 longs) at a time.  The 4 groups
       are transposed so that YMM register Ri holds
       { g0[i], g1[i], g2[i], g3[i] }.  A Batcher odd-even merge
       sorting network for 8 inputs (19 comparators, depth 6) is then
       applied as purely vertical min/max operations.  Finally the
       data is transposed back and stored.
     * Tail (1..3 remaining groups) handled by a scalar insertion
       sort on 8 elements.

   Only SSE2/AVX/AVX2 are used (no AVX-512).
   --------------------------------------------------------------- */

/*  AVX2 has no vpminsq/vpmaxsq for 64-bit signed integers, so build
    min/max from vpcmpgtq + vblendvpd.

    AT&T operand order:
        vpcmpgtq  %src2, %src1, %dst      ->  dst = (src1 >  src2) ? ~0 : 0
        vblendvpd %mask, %src2, %src1, %dst -> dst = mask_sign ? src2 : src1

    MINMAX(L, H, T, U):  L' = min(L,H),  H' = max(L,H)

        T = (L > H)                         (all-ones where L greater)
        U = T ? H : L   = min(L,H)          (vblendvpd T, H, L, U)
        H = T ? L : H   = max(L,H)          (vblendvpd T, L, H, H)
        L = U
*/
#define MINMAX(L, H, T, U)              \
    vpcmpgtq  H, L, T;                  \
    vblendvpd T, H, L, U;               \
    vblendvpd T, L, H, H;               \
    vmovdqa   U, L;

sort8:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rbx          /* rbx = n (element count)   */
    movq    %rsi, %r12          /* r12 = running base ptr    */

    movq    %rbx, %r13
    shrq    $3, %r13            /* r13 = number of groups    */
    testq   %r13, %r13
    je      .Ldone

    cmpq    $4, %r13
    jb      .Ltail

/* =================================================================
   Vector main loop: 4 groups (32 longs = 256 bytes) per iteration
   ================================================================= */
    .p2align 4
.Lvec_loop:

    /* ---- load the four "low halves" (elements 0..3 of each group) */
    vmovdqu   0(%r12), %ymm0          /* g0[0..3] */
    vmovdqu  64(%r12), %ymm1          /* g1[0..3] */
    vmovdqu 128(%r12), %ymm2          /* g2[0..3] */
    vmovdqu 192(%r12), %ymm3          /* g3[0..3] */

    /* 4x4 transpose of 64-bit elements -> rows 0..3 */
    vpunpcklqdq %ymm1, %ymm0, %ymm8   /* { g0[0],g1[0] | g0[2],g1[2] } */
    vpunpckhqdq %ymm1, %ymm0, %ymm9   /* { g0[1],g1[1] | g0[3],g1[3] } */
    vpunpcklqdq %ymm3, %ymm2, %ymm10  /* { g2[0],g3[0] | g2[2],g3[2] } */
    vpunpckhqdq %ymm3, %ymm2, %ymm11  /* { g2[1],g3[1] | g2[3],g3[3] } */

    vperm2i128 $0x20, %ymm10, %ymm8,  %ymm0   /* row0 = g*[0] */
    vperm2i128 $0x20, %ymm11, %ymm9,  %ymm1   /* row1 = g*[1] */
    vperm2i128 $0x31, %ymm10, %ymm8,  %ymm2   /* row2 = g*[2] */
    vperm2i128 $0x31, %ymm11, %ymm9,  %ymm3   /* row3 = g*[3] */

    /* ---- load the four "high halves" (elements 4..7 of each group) */
    vmovdqu  32(%r12), %ymm4          /* g0[4..7] */
    vmovdqu  96(%r12), %ymm5          /* g1[4..7] */
    vmovdqu 160(%r12), %ymm6          /* g2[4..7] */
    vmovdqu 224(%r12), %ymm7          /* g3[4..7] */

    vpunpcklqdq %ymm5, %ymm4, %ymm8
    vpunpckhqdq %ymm5, %ymm4, %ymm9
    vpunpcklqdq %ymm7, %ymm6, %ymm10
    vpunpckhqdq %ymm7, %ymm6, %ymm11

    vperm2i128 $0x20, %ymm10, %ymm8,  %ymm4   /* row4 = g*[4] */
    vperm2i128 $0x20, %ymm11, %ymm9,  %ymm5   /* row5 = g*[5] */
    vperm2i128 $0x31, %ymm10, %ymm8,  %ymm6   /* row6 = g*[6] */
    vperm2i128 $0x31, %ymm11, %ymm9,  %ymm7   /* row7 = g*[7] */

    /* ---- Batcher odd-even merge sorting network for 8 inputs -----
       Layer 1: (0,1) (2,3) (4,5) (6,7)
       Layer 2: (0,2) (1,3) (4,6) (5,7)
       Layer 3: (1,2) (5,6)
       Layer 4: (0,4) (1,5) (2,6) (3,7)
       Layer 5: (2,4) (3,5)
       Layer 6: (1,2) (3,4) (5,6)
       19 comparators, depth 6.
    */

    /* layer 1 */
    MINMAX(%ymm0, %ymm1, %ymm8,  %ymm9)
    MINMAX(%ymm2, %ymm3, %ymm10, %ymm11)
    MINMAX(%ymm4, %ymm5, %ymm12, %ymm13)
    MINMAX(%ymm6, %ymm7, %ymm14, %ymm15)

    /* layer 2 */
    MINMAX(%ymm0, %ymm2, %ymm8,  %ymm9)
    MINMAX(%ymm1, %ymm3, %ymm10, %ymm11)
    MINMAX(%ymm4, %ymm6, %ymm12, %ymm13)
    MINMAX(%ymm5, %ymm7, %ymm14, %ymm15)

    /* layer 3 */
    MINMAX(%ymm1, %ymm2, %ymm8,  %ymm9)
    MINMAX(%ymm5, %ymm6, %ymm10, %ymm11)

    /* layer 4 */
    MINMAX(%ymm0, %ymm4, %ymm8,  %ymm9)
    MINMAX(%ymm1, %ymm5, %ymm10, %ymm11)
    MINMAX(%ymm2, %ymm6, %ymm12, %ymm13)
    MINMAX(%ymm3, %ymm7, %ymm14, %ymm15)

    /* layer 5 */
    MINMAX(%ymm2, %ymm4, %ymm8,  %ymm9)
    MINMAX(%ymm3, %ymm5, %ymm10, %ymm11)

    /* layer 6 */
    MINMAX(%ymm1, %ymm2, %ymm8,  %ymm9)
    MINMAX(%ymm3, %ymm4, %ymm10, %ymm11)
    MINMAX(%ymm5, %ymm6, %ymm12, %ymm13)

    /* ---- transpose back and store --------------------------------
       row i = { g0[i], g1[i], g2[i], g3[i] }
       low halves come from rows 0..3, high halves from rows 4..7.
    */
    vpunpcklqdq %ymm1, %ymm0, %ymm8   /* { g0[0],g0[1] | g2[0],g2[1] } */
    vpunpckhqdq %ymm1, %ymm0, %ymm9   /* { g1[0],g1[1] | g3[0],g3[1] } */
    vpunpcklqdq %ymm3, %ymm2, %ymm10  /* { g0[2],g0[3] | g2[2],g2[3] } */
    vpunpckhqdq %ymm3, %ymm2, %ymm11  /* { g1[2],g1[3] | g3[2],g3[3] } */

    vperm2i128 $0x20, %ymm10, %ymm8,  %ymm12  /* g0[0..3] */
    vperm2i128 $0x20, %ymm11, %ymm9,  %ymm13  /* g1[0..3] */
    vperm2i128 $0x31, %ymm10, %ymm8,  %ymm14  /* g2[0..3] */
    vperm2i128 $0x31, %ymm11, %ymm9,  %ymm15  /* g3[0..3] */

    vmovdqu %ymm12,   0(%r12)
    vmovdqu %ymm13,  64(%r12)
    vmovdqu %ymm14, 128(%r12)
    vmovdqu %ymm15, 192(%r12)

    vpunpcklqdq %ymm5, %ymm4, %ymm8
    vpunpckhqdq %ymm5, %ymm4, %ymm9
    vpunpcklqdq %ymm7, %ymm6, %ymm10
    vpunpckhqdq %ymm7, %ymm6, %ymm11

    vperm2i128 $0x20, %ymm10, %ymm8,  %ymm12  /* g0[4..7] */
    vperm2i128 $0x20, %ymm11, %ymm9,  %ymm13  /* g1[4..7] */
    vperm2i128 $0x31, %ymm10, %ymm8,  %ymm14  /* g2[4..7] */
    vperm2i128 $0x31, %ymm11, %ymm9,  %ymm15  /* g3[4..7] */

    vmovdqu %ymm12,  32(%r12)
    vmovdqu %ymm13,  96(%r12)
    vmovdqu %ymm14, 160(%r12)
    vmovdqu %ymm15, 224(%r12)

    addq    $256, %r12
    subq    $4, %r13
    cmpq    $4, %r13
    jae     .Lvec_loop

/* =================================================================
   Tail: 0..3 remaining groups, scalar insertion sort per group
   ================================================================= */
.Ltail:
    vzeroupper
    testq   %r13, %r13
    je      .Ldone

.Ltail_group:
    movq    $1, %rcx                /* i = 1 */
.Lins_i:
    movq    (%r12,%rcx,8), %rax     /* key = a[i] */
    movq    %rcx, %rdx              /* j = i */
.Lins_j:
    movq    -8(%r12,%rdx,8), %r8    /* a[j-1] */
    cmpq    %rax, %r8
    jle     .Lins_place
    movq    %r8, (%r12,%rdx,8)      /* a[j] = a[j-1] */
    decq    %rdx
    jne     .Lins_j
.Lins_place:
    movq    %rax, (%r12,%rdx,8)
    incq    %rcx
    cmpq    $8, %rcx
    jb      .Lins_i

    addq    $64, %r12
    decq    %r13
    jne     .Ltail_group

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
