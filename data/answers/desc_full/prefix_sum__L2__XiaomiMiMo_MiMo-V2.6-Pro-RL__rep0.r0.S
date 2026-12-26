/*
 *  void prefix_sum(long n, const long *a, long *out);
 *
 *  out[i] = a[0] + a[1] + ... + a[i]    for 0 <= i < n
 *
 *  System V AMD64 ABI:  rdi = n,  rsi = a,  rdx = out
 *
 *  Strategy
 *  --------
 *  ymm6 holds the running total of all elements processed so far,
 *  replicated in all 4 lanes ("carry").
 *
 *  Blocks of 16 elements (4 x 256-bit vectors) are handled with an
 *  intra-vector prefix sum (2 vpermq/vpand/vpaddq steps each), then the
 *  per-vector totals are added as lane offsets obtained from a short
 *  serial scan of 4 broadcast sums.  This keeps the serial dependency
 *  chain short (about 8 cycles per 16 elements).
 *
 *  Leftover whole 4-element vectors are processed one at a time, and any
 *  remaining 0..3 elements are finished with scalar loads/stores.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        xorl    %ecx, %ecx              /* rcx = element index i = 0   */
        vpxor   %ymm6, %ymm6, %ymm6     /* ymm6 = broadcast carry = 0  */

        movq    %rdi, %r8
        shrq    $4, %r8                 /* r8 = n / 16                 */
        testq   %r8, %r8
        je      .Llt16

        .p2align 4
.Lblk16:
        vmovdqu     (%rsi,%rcx,8),  %ymm0
        vmovdqu     32(%rsi,%rcx,8),%ymm1
        vmovdqu     64(%rsi,%rcx,8),%ymm2
        vmovdqu     96(%rsi,%rcx,8),%ymm3

        /* ---- inclusive prefix inside each 256-bit vector ---- */
        vpermq      $0x93, %ymm0, %ymm4   /* [x3,x0,x1,x2]            */
        vpand       .Lsh1(%rip), %ymm4, %ymm4
        vpaddq      %ymm4, %ymm0, %ymm0   /* [x0,x0+x1,x1+x2,x2+x3]  */
        vpermq      $0x40, %ymm0, %ymm4
        vpand       .Lsh2(%rip), %ymm4, %ymm4
        vpaddq      %ymm4, %ymm0, %ymm0   /* local prefix             */

        vpermq      $0x93, %ymm1, %ymm5
        vpand       .Lsh1(%rip), %ymm5, %ymm5
        vpaddq      %ymm5, %ymm1, %ymm1
        vpermq      $0x40, %ymm1, %ymm5
        vpand       .Lsh2(%rip), %ymm5, %ymm5
        vpaddq      %ymm5, %ymm1, %ymm1

        vpermq      $0x93, %ymm2, %ymm4
        vpand       .Lsh1(%rip), %ymm4, %ymm4
        vpaddq      %ymm4, %ymm2, %ymm2
        vpermq      $0x40, %ymm2, %ymm4
        vpand       .Lsh2(%rip), %ymm4, %ymm4
        vpaddq      %ymm4, %ymm2, %ymm2

        vpermq      $0x93, %ymm3, %ymm5
        vpand       .Lsh1(%rip), %ymm5, %ymm5
        vpaddq      %ymm5, %ymm3, %ymm3
        vpermq      $0x40, %ymm3, %ymm5
        vpand       .Lsh2(%rip), %ymm5, %ymm5
        vpaddq      %ymm5, %ymm3, %ymm3

        /* ---- broadcast per-vector totals ---- */
        vpermq      $0xFF, %ymm0, %ymm4   /* b0 = sum of vector 0     */
        vpermq      $0xFF, %ymm1, %ymm5   /* b1                       */
        vpermq      $0xFF, %ymm2, %ymm7   /* b2                       */
        vpermq      $0xFF, %ymm3, %ymm8   /* b3                       */

        /* ---- lane offsets + new carry ---- */
        vpaddq      %ymm6,  %ymm0,  %ymm0   /* out0 = p0 + hold       */
        vpaddq      %ymm6,  %ymm4,  %ymm9   /* o1 = hold + b0         */
        vpaddq      %ymm5,  %ymm9,  %ymm10  /* o2 = o1 + b1           */
        vpaddq      %ymm7,  %ymm10, %ymm11  /* o3 = o2 + b2           */
        vpaddq      %ymm8,  %ymm11, %ymm6   /* hold' = o3 + b3        */

        vpaddq      %ymm9,  %ymm1, %ymm1
        vpaddq      %ymm10, %ymm2, %ymm2
        vpaddq      %ymm11, %ymm3, %ymm3

        vmovdqu     %ymm0, (%rdx,%rcx,8)
        vmovdqu     %ymm1, 32(%rdx,%rcx,8)
        vmovdqu     %ymm2, 64(%rdx,%rcx,8)
        vmovdqu     %ymm3, 96(%rdx,%rcx,8)

        addq        $16, %rcx
        decq        %r8
        jne         .Lblk16

        .p2align 4
.Llt16:
        /* remaining whole 4-element vectors: (n - i) / 4 */
        movq        %rdi, %r8
        subq        %rcx, %r8
        shrq        $2, %r8
        je          .Lscalar

        .p2align 4
.Lvec4:
        vmovdqu     (%rsi,%rcx,8), %ymm0
        vpermq      $0x93, %ymm0, %ymm4
        vpand       .Lsh1(%rip), %ymm4, %ymm4
        vpaddq      %ymm4, %ymm0, %ymm0
        vpermq      $0x40, %ymm0, %ymm4
        vpand       .Lsh2(%rip), %ymm4, %ymm4
        vpaddq      %ymm4, %ymm0, %ymm0
        vpaddq      %ymm6, %ymm0, %ymm0
        vmovdqu     %ymm0, (%rdx,%rcx,8)
        vpermq      $0xFF, %ymm0, %ymm6     /* new broadcast carry    */
        addq        $4, %rcx
        decq        %r8
        jne         .Lvec4

        .p2align 4
.Lscalar:
        vmovq       %xmm6, %rax             /* running total so far   */
.Lsloop:
        cmpq        %rdi, %rcx
        jae         .Ldone
        addq        (%rsi,%rcx,8), %rax
        movq        %rax, (%rdx,%rcx,8)
        incq        %rcx
        jmp         .Lsloop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .p2align 5
        /* .Lsh1: use lanes 1..3 of [x3,x0,x1,x2]  ->  [0,x0,x1,x2]     */
.Lsh1:  .quad   0, -1, -1, -1
        /* .Lsh2: use lanes 2..3 of [y0,y0,y0,y1]  ->  [0,0,y0,y1]     */
.Lsh2:  .quad   0, 0, -1, -1

        .section .note.GNU-stack,"",@progbits
