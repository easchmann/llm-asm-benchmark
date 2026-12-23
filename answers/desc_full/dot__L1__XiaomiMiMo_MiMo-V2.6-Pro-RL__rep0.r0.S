/*
 * double dot(long n, const double *x, const double *y)
 *
 * x86-64 System V ABI:  n = %rdi, x = %rsi, y = %rdx, result = %xmm0
 *
 * Strategy:
 *   - 256-bit (AVX) unrolled kernel: 16 elements per iteration,
 *     4 independent ymm accumulators (loads/mults/adds interleave well).
 *   - 4-elements-per-iteration kernel for the medium remainder.
 *   - scalar SSE2 tail for the last 0..3 elements.
 *   - Only caller-saved registers are used, so no stack frame is needed.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        vxorpd  %ymm0, %ymm0, %ymm0          /* 4 accumulators */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rdi, %rcx                    /* rcx = remaining elements */
        cmpq    $16, %rcx
        jb      .Llt16

        .p2align 5
.Lloop16:
        vmovupd (%rsi), %ymm4                 /* load 4 blocks of 4 doubles */
        vmovupd 32(%rsi), %ymm5
        vmovupd 64(%rsi), %ymm6
        vmovupd 96(%rsi), %ymm7

        vmulpd  (%rdx), %ymm4, %ymm4          /* x[i] * y[i] */
        vmulpd  32(%rdx), %ymm5, %ymm5
        vmulpd  64(%rdx), %ymm6, %ymm6
        vmulpd  96(%rdx), %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0           /* accumulate */
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lloop16

.Llt16:
        cmpq    $4, %rcx
        jb      .Lcombine

        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4

.Lcombine:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0           /* 4 doubles in %ymm0 */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0           /* (a+b, c+d) */
        vunpckhpd %xmm0, %xmm0, %xmm4         /* xmm4[0] = c+d */
        vaddsd  %xmm4, %xmm0, %xmm0           /* xmm0[0] = a+b+c+d */

        testq   %rcx, %rcx
        je      .Ldone

.Lloop1:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx
        jne     .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
