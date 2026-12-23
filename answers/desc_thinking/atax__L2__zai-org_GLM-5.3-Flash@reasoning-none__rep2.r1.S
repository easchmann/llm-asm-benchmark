/*
 * atax.S -- y = A^T (A x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64, GNU as, AT&T syntax:
 *   rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
 *
 * Algorithm:
 *   Pass 1: tmp[i] = dot(A row i, x)        (row-major, contiguous)
 *   Zero  : y = 0  (4-wide vector loop + scalar tail, correctly bounded)
 *   Pass 2: y += tmp[i] * A row i, i = 0..m-1   (A streamed sequentially)
 *
 * Uses SSE2 scalar + AVX (256-bit) vector ops only. No AVX-512, no calls.
 */

    .text
    .globl  atax
    .type   atax, @function
    .p2align 4
atax:
    pushq   %rbx
    pushq   %r15

    /* keep A base in rbx; rdx will walk the rows of A */
    movq    %rdx, %rbx
    /* r11 = n rounded down to a multiple of 8 */
    movq    %rsi, %r11
    andq    $-8, %r11

    /* ---------------- pass 1: tmp = A * x ---------------- */
    xorl    %r10d, %r10d                        /* i = 0 */
.Lp1_row:
    vxorpd  %ymm0, %ymm0, %ymm0                 /* vector accumulator 1 */
    vxorpd  %ymm1, %ymm1, %ymm1                 /* vector accumulator 2 */
    vxorpd  %xmm5, %xmm5, %xmm5                 /* scalar tail accumulator */
    xorl    %eax, %eax                          /* j = 0 (element index) */
    cmpq    %r11, %rax
    jae     .Lp1_after8
    .p2align 4
.Lp1_loop8:
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd 32(%rdx,%rax,8), %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .Lp1_loop8
.Lp1_after8:
    movq    %rsi, %r15
    andq    $7, %r15                            /* n mod 8 elements left */
    cmpq    $4, %r15
    jb      .Lp1_scalar
    /* one more 4-double chunk */
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    andq    $3, %r15
.Lp1_scalar:
    testq   %r15, %r15
    jz      .Lp1_hsum
    .p2align 4
.Lp1_sloop:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    incq    %rax
    decq    %r15
    jnz     .Lp1_sloop
.Lp1_hsum:
    /* horizontal sum of ymm0 + ymm1 (all 8 lanes), then add scalar tail */
    vaddpd        %ymm1, %ymm0, %ymm0
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0
    vpermilpd     $1, %xmm0, %xmm1
    vaddsd        %xmm1, %xmm0, %xmm0
    vaddsd        %xmm5, %xmm0, %xmm0
    vmovsd        %xmm0, (%r9,%r10,8)           /* tmp[i] = dot(row_i, x) */
    leaq    (%rdx,%rsi,8), %rdx                 /* advance to next row */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lp1_row

    /* ---------------- zero y ----------------
       vector loop stores 4 doubles while rax+4 <= n;
       scalar loop zeroes the remaining 0..3 doubles. */
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %xmm6, %xmm6, %xmm6
    xorl    %eax, %eax
.Lz_check:
    leaq    4(%rax), %rdx
    cmpq    %rsi, %rdx
    ja      .Lz_tail
    vmovupd %ymm7, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lz_check
.Lz_tail:
    cmpq    %rsi, %rax
    jae     .Lz_done
    vmovsd  %xmm6, (%r8,%rax,8)                 /* zero one double (8 bytes) */
    incq    %rax
    jmp     .Lz_tail
.Lz_done:

    /* ---------------- pass 2: y = A^T * tmp ----------------
       y += tmp[i] * A row i  for each i (keeps A accesses contiguous) */
    xorl    %r10d, %r10d
.Lp2_row:
    vbroadcastsd (%r9,%r10,8), %ymm4            /* tmp[i] in every lane */
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rbx,%rax,8), %rdx                 /* start of row i of A */
    xorl    %eax, %eax
    cmpq    %r11, %rax
    jae     .Lp2_after8
    .p2align 4
.Lp2_loop8:
    vmovupd (%rdx,%rax,8), %ymm2
    vmovupd 32(%rdx,%rax,8), %ymm3
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vaddpd  32(%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%r8,%rax,8)
    vmovupd %ymm3, 32(%r8,%rax,8)
    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .Lp2_loop8
.Lp2_after8:
    movq    %rsi, %r15
    andq    $7, %r15
    cmpq    $4, %r15
    jb      .Lp2_scalar
    /* 4-double tail chunk */
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    andq    $3, %r15
.Lp2_scalar:
    testq   %r15, %r15
    jz      .Lp2_next
    .p2align 4
.Lp2_sloop:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    incq    %rax
    decq    %r15
    jnz     .Lp2_sloop
.Lp2_next:
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lp2_row

    vzeroupper
    popq    %r15
    popq    %rbx
    ret

    .size   atax, .-atax
