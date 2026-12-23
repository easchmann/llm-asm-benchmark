/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = x, %rdx = y, result in %xmm0
 *
 * Vectorized with AVX/AVX2 (4 doubles per ymm), unrolled x2, with a
 * scalar tail for the last 0..3 elements.  No callee-saved registers
 * are touched, so no stack frame is needed.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        vxorpd  %ymm0, %ymm0, %ymm0         /* vector accumulator A       */
        vxorpd  %ymm3, %ymm3, %ymm3         /* vector accumulator B       */

        cmpq    $8, %rdi
        jl      .Llt8

        .p2align 4
.Lvec8:
        vmovupd (%rsi), %ymm1
        vmulpd  (%rdx), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm2
        vmulpd  32(%rdx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lvec8

.Llt8:
        cmpq    $4, %rdi
        jl      .Ltail
        vmovupd (%rsi), %ymm1
        vmulpd  (%rdx), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

.Ltail:
        vxorpd  %xmm2, %xmm2, %xmm2         /* scalar accumulator (0..3)  */
        testq   %rdi, %rdi
        je      .Lreduce
.Lscalar:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Lscalar

.Lreduce:
        vaddpd    %ymm3, %ymm0, %ymm0       /* A + B                      */
        vextractf128 $1, %ymm0, %xmm1       /* [e2, e3]                   */
        vaddpd    %xmm1, %xmm0, %xmm0       /* [e0+e2, e1+e3]             */
        vunpckhpd %xmm0, %xmm0, %xmm1       /* [e1+e3, e1+e3]             */
        vaddsd    %xmm1, %xmm0, %xmm0       /* (e0+e2) + (e1+e3)          */
        vaddsd    %xmm2, %xmm0, %xmm0       /* plus the scalar tail       */
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
