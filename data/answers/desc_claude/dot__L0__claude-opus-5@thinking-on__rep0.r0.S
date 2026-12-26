/* dot(long n, const double *x, const double *y) -> double
 *   s = 0; for (i=0;i<n;i++) s += x[i]*y[i]; return s;
 *
 * System V AMD64: rdi = n, rsi = x, rdx = y, result in xmm0.
 * Uses AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        /* four independent accumulators */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        movq    %rdi, %rax              /* rax = remaining elements */
        xorl    %ecx, %ecx              /* rcx = index */

        cmpq    $16, %rax
        jl      .Ltail8

        .align  16
.Lloop16:
        vmovupd (%rsi,%rcx,8), %ymm4
        vmulpd  (%rdx,%rcx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi,%rcx,8), %ymm5
        vmulpd  32(%rdx,%rcx,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd 64(%rsi,%rcx,8), %ymm6
        vmulpd  64(%rdx,%rcx,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%rsi,%rcx,8), %ymm7
        vmulpd  96(%rdx,%rcx,8), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %rcx
        subq    $16, %rax
        cmpq    $16, %rax
        jge     .Lloop16

.Ltail8:
        cmpq    $8, %rax
        jl      .Ltail4

        vmovupd (%rsi,%rcx,8), %ymm4
        vmulpd  (%rdx,%rcx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi,%rcx,8), %ymm5
        vmulpd  32(%rdx,%rcx,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        addq    $8, %rcx
        subq    $8, %rax

.Ltail4:
        cmpq    $4, %rax
        jl      .Lreduce

        vmovupd (%rsi,%rcx,8), %ymm4
        vmulpd  (%rdx,%rcx,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        addq    $4, %rcx
        subq    $4, %rax

.Lreduce:
        /* horizontal reduction of ymm0..ymm3 into xmm0 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* scalar remainder: 0..3 elements */
        testq   %rax, %rax
        jle     .Ldone

        .align  16
.Lscalar:
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rcx
        subq    $1, %rax
        jnz     .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
