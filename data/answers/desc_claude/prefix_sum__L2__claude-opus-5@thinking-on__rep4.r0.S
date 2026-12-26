/* prefix_sum: out[i] = sum_{j<=i} a[j]  (long, 64-bit signed)
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * Strategy: AVX2 in-register prefix sums over 4-element vectors, unrolled
 * by two vectors (8 elements) per iteration.  The loop-carried dependency
 * is a single vpaddq (the broadcast of the block total is computed off the
 * critical path), so the carry chain costs ~1 cycle per 8 elements.
 * A scalar loop handles the tail (and small n).
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    xorl    %eax, %eax              /* rax = running sum (scalar) */
    xorl    %ecx, %ecx              /* rcx = element index i      */
    testq   %rdi, %rdi
    jle     .Ldone                  /* defensive: n <= 0 -> nothing */

    cmpq    $8, %rdi
    jl      .Lscalar_check          /* too small to vectorize */

    movq    %rdi, %r8
    andq    $-8, %r8                /* r8 = n rounded down to multiple of 8 */

    vpxor   %xmm4, %xmm4, %xmm4     /* ymm4 = 0 (blend source)        */
    vpxor   %xmm5, %xmm5, %xmm5     /* ymm5 = broadcast running total */

    .p2align 4
.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0            /* v0 = a[i+0 .. i+3] */
    vmovdqu 32(%rsi,%rcx,8), %ymm1          /* v1 = a[i+4 .. i+7] */

    /* ---- in-register prefix sum of ymm0 ---- */
    vpermq      $0x90, %ymm0, %ymm2         /* [x, v0, v1, v2]     */
    vpblendd    $0x03, %ymm4, %ymm2, %ymm2  /* [0, v0, v1, v2]     */
    vpaddq      %ymm2, %ymm0, %ymm0
    vperm2i128  $0x08, %ymm0, %ymm0, %ymm2  /* [0, 0, w0, w1]      */
    vpaddq      %ymm2, %ymm0, %ymm0         /* ymm0 = p0 (local)   */

    /* ---- in-register prefix sum of ymm1 ---- */
    vpermq      $0x90, %ymm1, %ymm3
    vpblendd    $0x03, %ymm4, %ymm3, %ymm3
    vpaddq      %ymm3, %ymm1, %ymm1
    vperm2i128  $0x08, %ymm1, %ymm1, %ymm3
    vpaddq      %ymm3, %ymm1, %ymm1         /* ymm1 = p1 (local)   */

    /* fold first vector's total into the second (off critical path) */
    vpermq      $0xFF, %ymm0, %ymm2         /* bcast p0[3]         */
    vpaddq      %ymm2, %ymm1, %ymm1         /* p1' = p1 + total0   */
    vpermq      $0xFF, %ymm1, %ymm3         /* bcast total of 8    */

    /* ---- add carried-in running total and store ---- */
    vpaddq      %ymm5, %ymm0, %ymm0
    vmovdqu     %ymm0, (%rdx,%rcx,8)
    vpaddq      %ymm5, %ymm1, %ymm1
    vmovdqu     %ymm1, 32(%rdx,%rcx,8)

    vpaddq      %ymm5, %ymm3, %ymm5         /* carry update: 1 add */

    addq    $8, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec

    vmovq   %xmm5, %rax                     /* running sum -> rax  */

.Lscalar_check:
    cmpq    %rdi, %rcx
    jge     .Ldone

    .p2align 4
.Lscalar:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
