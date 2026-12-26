/* trmv.s - Lower triangular matrix-vector multiplication (AVX2) */
#include <stddef.h>

.text
.global trmv
.type trmv, @function

trmv:
    /* System V AMD64 calling convention:
     *   rdi = n (long)
     *   rsi = L (const double*)
     *   rdx = x (const double*)
     *   rcx = y (double*)
     * All arrays non-overlapping, n >= 1.
     * L is row-major n x n, lower triangular (j <= i used).
     * Compute y = L * x.
     */

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = L */
    movq    %rdx, %r14        /* r14 = x */
    movq    %rcx, %r15        /* r15 = y */

    /* Compute row stride in bytes: stride = n * 8 */
    movq    %r12, %r10
    shlq    $3, %r10          /* r10 = stride */

    /* Outer loop index i */
    xorq    %rbx, %rbx        /* i = 0 */
    /* Current row pointer */
    movq    %r13, %r8         /* row_ptr = L */

    testq   %r12, %r12
    jle     .L_done           /* n <= 0 (should not happen per spec) */

.L_outer:
    /* Vector accumulator (4 doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0
    /* Scalar accumulator for tail */
    xorpd   %xmm2, %xmm2
    /* Inner loop index j */
    xorq    %r9, %r9          /* j = 0 */

.L_inner_vec:
    /* Check if we have at least 4 elements left: j+3 <= i */
    leaq    3(%r9), %r11
    cmpq    %rbx, %r11
    jg      .L_inner_scalar   /* not enough for a full vector */

    /* Load 4 doubles from L[row_ptr + j*8] and x[j*8] */
    vmovupd (%r8,%r9,8), %ymm1
    vmovupd (%r14,%r9,8), %ymm3
    /* Multiply and accumulate */
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9           /* j += 4 */
    jmp     .L_inner_vec

.L_inner_scalar:
    /* Process remaining 1-3 elements */
    cmpq    %rbx, %r9
    jg      .L_inner_done
    movsd   (%r8,%r9,8), %xmm1
    mulsd   (%r14,%r9,8), %xmm1
    addsd   %xmm1, %xmm2
    incq    %r9
    jmp     .L_inner_scalar

.L_inner_done:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd       %xmm1, %xmm0, %xmm0 /* xmm0 = low128 + high128 */
    vhaddpd      %xmm0, %xmm0, %xmm0 /* xmm0[63:0] = sum of 4 elements */
    /* Add scalar tail */
    vaddsd       %xmm0, %xmm2, %xmm2

    /* Store result to y[i] */
    movsd   %xmm2, (%r15,%rbx,8)

    /* Next row */
    incq    %rbx
    addq    %r10, %r8         /* row_ptr += stride */
    cmpq    %r12, %rbx
    jl      .L_outer

.L_done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
