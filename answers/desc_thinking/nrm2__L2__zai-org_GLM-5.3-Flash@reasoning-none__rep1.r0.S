/* call-id: 778174 */
/*
 * double nrm2(long n, const double *x);
 *
 * Computes the Euclidean norm: sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 *
 * System V AMD64 ABI: n -> %rdi, x -> %rsi, result -> %xmm0.
 * Uses 256-bit AVX ops with four independent accumulators for the
 * bulk of the data, a single vector op for leftover 4-element chunks,
 * and scalar ops for the remaining 1-3 elements. No branches on data,
 * no calls, handles arbitrary (unaligned) x and any n >= 1.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* accumulators: ymm0..ymm3 (vector part), xmm8 (scalar tail) */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8

        /* defensive: n <= 0 -> 0.0 (contract says n >= 1) */
        testq   %rdi, %rdi
        jle     .Ldone

        /* %rcx = number of 4-element (32-byte) chunks */
        movq    %rdi, %rcx
        shrq    $2, %rcx

        cmpq    $4, %rcx
        jb      .Lchunks

        .p2align 4
.Lloop16:                                   /* 16 doubles per iteration */
        vmovupd    (%rsi), %ymm4
        vmovupd  32(%rsi), %ymm5
        vmovupd  64(%rsi), %ymm6
        vmovupd  96(%rsi), %ymm7
        vmulpd   %ymm4, %ymm4, %ymm4
        vmulpd   %ymm5, %ymm5, %ymm5
        vmulpd   %ymm6, %ymm6, %ymm6
        vmulpd   %ymm7, %ymm7, %ymm7
        vaddpd   %ymm4, %ymm0, %ymm0
        vaddpd   %ymm5, %ymm1, %ymm1
        vaddpd   %ymm6, %ymm2, %ymm2
        vaddpd   %ymm7, %ymm3, %ymm3
        addq     $128, %rsi
        subq     $4, %rcx
        cmpq     $4, %rcx
        jae      .Lloop16

.Lchunks:                                   /* leftover 1..3 chunks of 4 doubles */
        testq    %rcx, %rcx
        jz       .Lscal
        .p2align 4
.Lloop4:
        vmovupd  (%rsi), %ymm4
        vmulpd   %ymm4, %ymm4, %ymm4
        vaddpd   %ymm4, %ymm0, %ymm0
        addq     $32, %rsi
        subq     $1, %rcx
        jnz      .Lloop4

.Lscal:                                     /* leftover n & 3 scalars */
        movl     %edi, %ecx
        andl     $3, %ecx
        jz       .Lreduce
        .p2align 4
.LloopS:
        vmovsd   (%rsi), %xmm4
        vmulsd   %xmm4, %xmm4, %xmm4
        vaddsd   %xmm4, %xmm8, %xmm8
        addq     $8, %rsi
        subl     $1, %ecx
        jnz      .LloopS

.Lreduce:                                   /* horizontal sum, then sqrt */
        vaddpd      %ymm1, %ymm0, %ymm0
        vaddpd      %ymm3, %ymm2, %ymm2
        vaddpd      %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vpermilpd   $1, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        vaddsd      %xmm8, %xmm0, %xmm0
        vsqrtsd     %xmm0, %xmm0, %xmm0

.Ldone:
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
