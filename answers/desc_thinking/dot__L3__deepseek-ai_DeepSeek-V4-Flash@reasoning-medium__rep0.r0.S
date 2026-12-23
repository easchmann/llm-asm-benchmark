/* dot product: x86-64, AT&T syntax, GNU as, AVX2 */

    .text
    .globl dot
dot:
    /* rdi = n, rsi = x, rdx = y */
    /* Initialize four independent accumulators (ymm0-ymm3) */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorq %rcx, %rcx                /* i = 0 */

    /* Large loop: process 16 doubles per iteration */
    cmpq $16, %rdi
    jl   .Lskip_big

.Lbig_loop:
    /* x[i..i+3] * y[i..i+3] -> ymm0 */
    vmovupd (%rsi,%rcx,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    /* x[i+4..i+7] * y[i+4..i+7] -> ymm1 */
    vmovupd 32(%rsi,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    /* x[i+8..i+11] * y[i+8..i+11] -> ymm2 */
    vmovupd 64(%rsi,%rcx,8), %ymm4
    vmovupd 64(%rdx,%rcx,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    /* x[i+12..i+15] * y[i+12..i+15] -> ymm3 */
    vmovupd 96(%rsi,%rcx,8), %ymm4
    vmovupd 96(%rdx,%rcx,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $16, %rcx
    movq %rdi, %r8
    subq %rcx, %r8                /* remaining = n - i */
    cmpq $16, %r8
    jge  .Lbig_loop

.Lskip_big:
    /* Process chunks of 4 doubles if applicable */
    movq %rdi, %r8
    subq %rcx, %r8
    cmpq $4, %r8
    jl   .Lreduce_and_scalar

.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0    /* add to ymm0 only */
    addq $4, %rcx
    movq %rdi, %r8
    subq %rcx, %r8
    cmpq $4, %r8
    jge  .Lloop4

.Lreduce_and_scalar:
    /* Combine the four accumulators into one */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    /* Horizontal sum of ymm0 -> scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      /* xmm0 = [a0+a2, a1+a3] */
    vunpckhpd %xmm0, %xmm0, %xmm1    /* xmm1 = [a1+a3, a1+a3] */
    vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0[0] = total sum */

    /* Scalar tail (at most 3 elements) */
    cmpq %rcx, %rdi
    jle  .Ldone

.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %rcx, %rdi
    jg    .Lscalar_loop

.Ldone:
    vzeroupper
    ret
