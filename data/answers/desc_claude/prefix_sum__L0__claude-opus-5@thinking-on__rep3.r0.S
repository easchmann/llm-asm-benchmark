/* prefix_sum: out[i] = sum of a[0..i]  (long, 64-bit signed)
 *
 *   void prefix_sum(long n, const long *a, long *out)
 *      rdi = n, rsi = a, rdx = out
 *
 * Main loop processes 8 elements per iteration with AVX2:
 *   - an in-register prefix sum of each 4-wide vector
 *     (per-lane shift+add, then lane-0 total propagated to lane 1)
 *   - the running total is kept broadcast in ymm3 so that the only
 *     loop-carried dependency is a single vpaddq per 8 elements.
 * A scalar loop handles the remaining (< 8) elements.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax                  /* s = 0                      */
    xorl    %ecx, %ecx                  /* i = 0                      */
    cmpq    $8, %rdi
    jl      .Ltail_check                /* too short for the SIMD loop */

    vpxor   %xmm5, %xmm5, %xmm5         /* all-zero vector            */
    vpxor   %xmm3, %xmm3, %xmm3         /* broadcast running sum = 0  */

    movq    %rdi, %r8
    andq    $-8, %r8                    /* iterate while i < n & ~7   */

    .p2align 4
.Lloop8:
    vmovdqu (%rsi,%rcx,8), %ymm0        /* a[i+0 .. i+3]              */
    vmovdqu 32(%rsi,%rcx,8), %ymm1      /* a[i+4 .. i+7]              */

    /* ---- in-vector prefix sum of ymm0 ---- */
    vpslldq $8, %ymm0, %ymm2            /* [0,x0 | 0,x2]              */
    vpaddq  %ymm2, %ymm0, %ymm0         /* [x0,x0+x1 | x2,x2+x3]      */
    vpermq  $0x50, %ymm0, %ymm2         /* [q0,q0 | q1,q1]            */
    vpblendd $0x0F, %ymm5, %ymm2, %ymm2 /* [0,0 | q1,q1]              */
    vpaddq  %ymm2, %ymm0, %ymm0         /* prefix of 4                */

    /* ---- in-vector prefix sum of ymm1 ---- */
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1
    vpermq  $0x50, %ymm1, %ymm2
    vpblendd $0x0F, %ymm5, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1         /* prefix of 4                */

    /* ---- stitch the two halves together ---- */
    vpermq  $0xFF, %ymm0, %ymm4         /* broadcast total of first 4 */
    vpaddq  %ymm4, %ymm1, %ymm1         /* prefix over all 8          */
    vpermq  $0xFF, %ymm1, %ymm4         /* broadcast total of all 8   */

    /* ---- add the running sum and store ---- */
    vpaddq  %ymm3, %ymm0, %ymm0
    vpaddq  %ymm3, %ymm1, %ymm1
    vmovdqu %ymm0, (%rdx,%rcx,8)
    vmovdqu %ymm1, 32(%rdx,%rcx,8)

    vpaddq  %ymm4, %ymm3, %ymm3         /* s += block total           */

    addq    $8, %rcx
    cmpq    %r8, %rcx
    jl      .Lloop8

    vmovq   %xmm3, %rax                 /* carry running sum to scalar */
    vzeroupper

.Ltail_check:
    cmpq    %rdi, %rcx
    jge     .Ldone

    .p2align 4
.Ltail:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Ltail

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
