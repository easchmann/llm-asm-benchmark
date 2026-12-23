/* call-id: 366995 */
/* double nrm2(long n, const double *x)
 *   returns sqrt(sum_{i<n} x[i]*x[i])
 *
 * n   -> %rdi
 * x   -> %rsi
 * ret -> %xmm0
 *
 * Uses SSE2/AVX only (no FMA, no AVX-512).
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* four independent accumulators (zeroing xmm zeroes the full ymm) */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        movq    %rdi, %rcx              /* remaining element count */
        xorl    %eax, %eax              /* current index           */

        .p2align 4
.Lchk16:
        cmpq    $16, %rcx
        jl      .Lmerge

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
        subq    $16, %rcx
        jmp     .Lchk16

        .p2align 4
.Lmerge:
        /* collapse the four vector accumulators into ymm0 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        .p2align 4
.Lchk4:
        cmpq    $4, %rcx
        jl      .Lreduce

        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $4, %rax
        subq    $4, %rcx
        jmp     .Lchk4

        .p2align 4
.Lreduce:
        /* horizontal sum of ymm0 into xmm0 (scalar, low lane) */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        .p2align 4
.Ltail1:
        testq   %rcx, %rcx
        jle     .Ldone

        vmovsd  (%rsi,%rax,8), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        addq    $1, %rax
        subq    $1, %rcx
        jmp     .Ltail1

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
