/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:
 *     n  -> %rdi
 *     x  -> %rsi
 *     y  -> %rdx
 *     result -> %xmm0
 *
 * GNU as, AT&T syntax, x86-64 Linux.  SSE2/AVX/AVX2 only.
 */

        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        /* ymm0/ymm1 : 8 partial sums, 4 doubles each (AVX registers are
           caller-saved, so nothing needs to be preserved).               */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

        movq    %rdi, %rcx              /* rcx = number of elements left */
        testq   %rcx, %rcx
        jle     .Ldone                   /* n <= 0 -> return 0.0 */

        cmpq    $8, %rcx
        jb      .Lreduce                 /* fewer than 8 elements: skip SIMD loop */

        .align  16
.Lloop:                                 /* handle 8 doubles per iteration */
        vmovupd (%rsi), %ymm2           /* x[i] .. x[i+3]   (unaligned safe) */
        vmovupd (%rdx), %ymm3           /* y[i] .. y[i+3] */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm2         /* x[i+4] .. x[i+7] */
        vmovupd 32(%rdx), %ymm3         /* y[i+4] .. y[i+7] */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lloop

.Lreduce:                               /* horizontal reduction: 8 partials -> 1 */
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* high lane */
        vaddpd      %xmm1, %xmm0, %xmm0
        vpermilpd   $1, %xmm0, %xmm1    /* swap the two doubles in xmm0 */
        vaddsd      %xmm1, %xmm0, %xmm0 /* xmm0[0] = sum of the 8 partials */

        testq   %rcx, %rcx
        je      .Ldone

.Ltail:                                 /* remaining elements (0..7) */
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail

.Ldone:
        vzeroupper                      /* avoid AVX/SSE transition penalties */
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
