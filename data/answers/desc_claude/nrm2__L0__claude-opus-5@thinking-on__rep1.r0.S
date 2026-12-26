/* nrm2: double nrm2(long n, const double *x)
 *   returns sqrt(sum_{i=0}^{n-1} x[i]*x[i])
 *
 * SysV x86-64:  %rdi = n, %rsi = x, result in %xmm0
 * Uses AVX only (no FMA, no AVX-512).
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        vxorpd  %xmm0, %xmm0, %xmm0        /* acc0 */
        vxorpd  %xmm1, %xmm1, %xmm1        /* acc1 */
        vxorpd  %xmm2, %xmm2, %xmm2        /* acc2 */
        vxorpd  %xmm3, %xmm3, %xmm3        /* acc3 */

        xorl    %eax, %eax                 /* i = 0 */

        cmpq    $16, %rdi
        jl      .Lblk4

        leaq    -16(%rdi), %rdx            /* bound = n - 16 */
        .p2align 4
.Lloop16:
        vmovupd   (%rsi,%rax,8), %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm5
        vmovupd 64(%rsi,%rax,8), %ymm6
        vmovupd 96(%rsi,%rax,8), %ymm7

        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %rax
        cmpq    %rdx, %rax
        jle     .Lloop16

.Lblk4:
        leaq    -4(%rdi), %rdx             /* bound = n - 4 */
        cmpq    %rdx, %rax
        jg      .Lreduce
        .p2align 4
.Lloop4:
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %rdx, %rax
        jle     .Lloop4

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        cmpq    %rdi, %rax
        jge     .Lsqrt
        .p2align 4
.Lscalar:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lscalar

.Lsqrt:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
