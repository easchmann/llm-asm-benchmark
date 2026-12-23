    .text
    .globl  dot
    .type   dot, @function
dot:
    /*
     * double dot(long n, const double *x, const double *y)
     *   %rdi = n, %rsi = x, %rdx = y   ->   result in %xmm0
     *
     * 1) main loop : 16 doubles / iteration (4 x ymm, 4 accumulators)
     * 2) loop      :  4 doubles / iteration
     * 3) tail      :  2 doubles (SSE2), then 1 double, if needed
     * 4) horizontal reduction of the 4 ymm accumulators + tail sums
     */

    movq    %rdi, %rcx              /* rcx = n (remaining)  */
    movq    %rsi, %r8               /* r8  = x pointer      */
    movq    %rdx, %r9               /* r9  = y pointer      */

    vxorpd  %ymm0, %ymm0, %ymm0     /* 4 independent accumulators */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmpq    $16, %rcx
    jb      .Lskip16

    .p2align 4
.Lloop16:                           /* process 16 doubles per iteration */
    vmovupd (%r8),       %ymm4
    vmovupd 32(%r8),     %ymm5
    vmovupd 64(%r8),     %ymm6
    vmovupd 96(%r8),     %ymm7

    vmulpd  (%r9),       %ymm4, %ymm4
    vmulpd  32(%r9),     %ymm5, %ymm5
    vmulpd  64(%r9),     %ymm6, %ymm6
    vmulpd  96(%r9),     %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %r8
    addq    $128, %r9
    subq    $16,  %rcx
    cmpq    $16,  %rcx
    jae     .Lloop16

.Lskip16:
    vxorpd  %ymm4, %ymm4, %ymm4     /* accumulator for 4-wide leftovers */

    .p2align 4
.Lloop4:                            /* process 4 doubles per iteration */
    cmpq    $4, %rcx
    jb      .Lfold
    vmovupd (%r8), %ymm5
    vmulpd  (%r9), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $32, %r8
    addq    $32, %r9
    subq    $4,  %rcx
    jmp     .Lloop4

.Lfold:
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0     /* ymm0 = s0 s1 s2 s3 */

    vxorpd  %xmm6, %xmm6, %xmm6     /* accumulator for the 2-wide tail */

    cmpq    $2, %rcx
    jb      .Ltail1
    vmovupd (%r8), %xmm5
    vmulpd  (%r9), %xmm5, %xmm5
    vaddpd  %xmm5, %xmm6, %xmm6
    addq    $16, %r8
    addq    $16, %r9
    subq    $2,  %rcx

.Ltail1:
    testq   %rcx, %rcx
    jz      .Lreduce
    vmovsd  (%r8), %xmm5            /* last single element */
    vmulsd  (%r9), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6

.Lreduce:                           /* horizontal reduction */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits of ymm0 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* [s0+s2, s1+s3]        */
    vaddpd  %xmm6, %xmm0, %xmm0     /* add the tail products */
    vpermilpd $1, %xmm0, %xmm1      /* swap the two doubles  */
    vaddsd  %xmm1, %xmm0, %xmm0     /* final sum -> xmm0     */
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
