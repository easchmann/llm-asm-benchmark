/* call-id: 855980 */
/* double nrm2(long n, const double *x)
 *   returns sqrt( sum_{i=0}^{n-1} x[i]*x[i] )
 *
 * n   -> %rdi
 * x   -> %rsi
 * ret -> %xmm0
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* four independent accumulators (also clears the upper ymm halves) */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        movq    %rdi, %rdx              /* remaining element count */
        xorl    %ecx, %ecx              /* element index           */

        cmpq    $16, %rdx
        jl      .Lreduce4

        .p2align 4
.Lloop16:
        vmovupd   (%rsi,%rcx,8), %ymm4
        vmovupd 32(%rsi,%rcx,8), %ymm5
        vmovupd 64(%rsi,%rcx,8), %ymm6
        vmovupd 96(%rsi,%rcx,8), %ymm7

        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %rcx
        subq    $16, %rdx
        cmpq    $16, %rdx
        jge     .Lloop16

.Lreduce4:
        /* merge the four vector accumulators into ymm0 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        cmpq    $4, %rdx
        jl      .Lhoriz

        .p2align 4
.Lloop4:
        vmovupd (%rsi,%rcx,8), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rcx
        subq    $4, %rdx
        cmpq    $4, %rdx
        jge     .Lloop4

.Lhoriz:
        /* horizontal sum of the 4 lanes of ymm0 into xmm0[0] */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        testq   %rdx, %rdx
        jz      .Lfinish

        .p2align 4
.Lloop1:
        vmovsd  (%rsi,%rcx,8), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $1, %rcx
        decq    %rdx
        jnz     .Lloop1

.Lfinish:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
