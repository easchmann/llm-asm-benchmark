/* double dot(long n, const double *x, const double *y)
 *
 *   rdi = n, rsi = x, rdx = y
 *   returns sum_{i=0}^{n-1} x[i] * y[i] in xmm0
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * AVX (256-bit), 4 accumulators, unrolled 16 elements per iteration.
 */
    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0     /* four independent partial sums */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rcx, %rcx              /* i = 0 */
    movq    %rdi, %rax
    shrq    $4, %rax                /* number of full 16-element blocks */
    je      .Ltail

    .p2align 4
.Lloop16:
    vmovupd   (%rsi,%rcx,8), %ymm4
    vmulpd    (%rdx,%rcx,8), %ymm4, %ymm4
    vmovupd 32(%rsi,%rcx,8), %ymm5
    vmulpd  32(%rdx,%rcx,8), %ymm5, %ymm5
    vmovupd 64(%rsi,%rcx,8), %ymm6
    vmulpd  64(%rdx,%rcx,8), %ymm6, %ymm6
    vmovupd 96(%rsi,%rcx,8), %ymm7
    vmulpd  96(%rdx,%rcx,8), %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rcx
    subq    $1, %rax
    jne     .Lloop16

.Ltail:
    movq    %rdi, %rax
    subq    %rcx, %rax              /* remaining elements: 0..15 */

    testq   $8, %rax
    je      .Ltail4
    vmovupd   (%rsi,%rcx,8), %ymm4
    vmulpd    (%rdx,%rcx,8), %ymm4, %ymm4
    vmovupd 32(%rsi,%rcx,8), %ymm5
    vmulpd  32(%rdx,%rcx,8), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $8, %rcx

.Ltail4:
    testq   $4, %rax
    je      .Ltail2
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  (%rdx,%rcx,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rcx

.Ltail2:
    testq   $2, %rax
    je      .Ltail1
    vmovupd (%rsi,%rcx,8), %xmm4    /* xmm4 = [x0, x1]; ymm4 upper half = 0 */
    vmulpd  (%rdx,%rcx,8), %xmm4, %xmm4
    vaddpd  %ymm4, %ymm0, %ymm0     /* full 256-bit add: lanes 2..3 gain +0.0 */
    addq    $2, %rcx

.Ltail1:
    testq   $1, %rax
    je      .Lreduce
    vmovsd  (%rsi,%rcx,8), %xmm4    /* xmm4 = [x0, 0]; ymm4 upper half = 0 */
    vmulsd  (%rdx,%rcx,8), %xmm4, %xmm4
    vaddpd  %ymm4, %ymm0, %ymm0     /* only lane 0 gains x0*y0 */

.Lreduce:
    /* combine the 4 vector accumulators, then reduce to a scalar */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = final result */

    vzeroupper                      /* clear upper lanes, keep xmm0 */
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
