/* gesummv.S - AVX2 implementation of y = alpha*A*x + beta*B*x */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

#include <stddef.h>

.section .text
.align 16
.globl gesummv
.type gesummv, @function

gesummv:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers we will use
     * ---------------------------------------------------------- */
    pushq   %r12
    pushq   %r13

    /* ------------------------------------------------------------
     * Argument registers (System V AMD64):
     *   RDI = n (long)
     *   XMM0 = alpha (double)
     *   XMM1 = beta  (double)
     *   RSI = A (const double*)
     *   RDX = B (const double*)
     *   RCX = tmp (double*)
     *   R8  = x (const double*)
     *   R9  = y (double*)
     * ---------------------------------------------------------- */

    /* Save alpha, beta in callee-saved XMM registers */
    vmovapd %xmm0, %xmm6        /* XMM6 = alpha */
    vmovapd %xmm1, %xmm7        /* XMM7 = beta  */

    /* Compute n8 = n * 8 (byte stride between rows) */
    movq    %rdi, %r10          /* R10 = n */
    leaq    (%r10,%r10,4), %r10 /* R10 = n*5 */
    leaq    (%r10,%r10), %r10   /* R10 = n*10 */
    salq    $3, %r10            /* R10 = n*80? Wait, better: n*8 */
    /* Actually simpler: */
    movq    %rdi, %r10
    salq    $3, %r10            /* R10 = n * 8 */

    /* Compute n_vec = n & ~3 (largest multiple of 4 <= n) */
    movq    %rdi, %r12
    andq    $-4, %r12           /* R12 = n_vec */

    /* Save tmp base address in R13 (callee-saved) */
    movq    %rcx, %r13          /* R13 = tmp base */

    /* ------------------------------------------------------------
     * PASS 1: tmp = A * x
     * ---------------------------------------------------------- */
    movq    %rdi, %r11          /* R11 = row counter = n */
    movq    %rsi, %rax          /* RAX will be used as A_row_ptr (but we need RSI for A_row_ptr) */
    /* Let's use RSI as A_row_ptr (updated each row) */
    /* RCX = tmp_ptr (current element of tmp) */
    /* R8  = x base (constant) */
    /* R10 = n8 (row stride in bytes) */
    /* R12 = n_vec */

pass1_outer:
    /* Zero accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector inner loop: j = 0; j < n_vec; j += 4 */
    xorq    %rax, %rax          /* RAX = column byte offset / 8 */

    testq   %r12, %r12
    je      pass1_scalar_start

pass1_vector_loop:
    /* Load 4 doubles from A[row, j:j+4] */
    vmovupd (%rsi,%rax,8), %ymm1
    /* Load 4 doubles from x[j:j+4] */
    vmovupd (%r8,%rax,8), %ymm2
    /* Multiply and accumulate */
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %r12, %rax
    jl      pass1_vector_loop

pass1_scalar_start:
    /* Horizontal reduction of YMM0 -> XMM0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    /* XMM0 now holds sum of 4 lanes in low 64 bits */

    /* Scalar remainder loop: j = n_vec; j < n; j++ */
    /* RAX currently = n_vec */
    cmpq    %rdi, %rax
    jge     pass1_store

pass1_scalar_loop:
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      pass1_scalar_loop

pass1_store:
    /* Store result to tmp */
    vmovsd  %xmm0, (%rcx)

    /* Advance pointers for next row */
    addq    $8, %rcx            /* tmp_ptr += 8 */
    addq    %r10, %rsi          /* A_row_ptr += n8 */

    /* Decrement row counter */
    decq    %r11
    jnz     pass1_outer

    /* ------------------------------------------------------------
     * PASS 2: y = alpha*tmp + beta*(B*x)
     * ---------------------------------------------------------- */
    movq    %rdi, %r11          /* R11 = row counter = n */
    movq    %rdx, %rsi          /* RSI = B_row_ptr (reuse RSI) */
    movq    %r13, %rcx          /* RCX = tmp_ptr (reset from saved base) */
    /* R9 = y_ptr (output) */
    /* R8 = x base */
    /* R10 = n8 */
    /* R12 = n_vec */
    /* XMM6 = alpha, XMM7 = beta */

pass2_outer:
    /* Zero accumulator for B*x */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector inner loop */
    xorq    %rax, %rax

    testq   %r12, %r12
    je      pass2_scalar_start

pass2_vector_loop:
    vmovupd (%rsi,%rax,8), %ymm1   /* B[row, j:j+4] */
    vmovupd (%r8,%rax,8), %ymm2    /* x[j:j+4] */
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %r12, %rax
    jl      pass2_vector_loop

pass2_scalar_start:
    /* Horizontal reduction */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    /* XMM0 = sum_Bx */

    /* Scalar remainder */
    cmpq    %rdi, %rax
    jge     pass2_combine

pass2_scalar_loop:
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      pass2_scalar_loop

pass2_combine:
    /* XMM0 = beta * sum_Bx */
    vmulsd  %xmm7, %xmm0, %xmm0

    /* Load tmp[i] and compute alpha * tmp[i] */
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1

    /* y[i] = alpha*tmp[i] + beta*sum_Bx */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Store result */
    vmovsd  %xmm0, (%r9)

    /* Advance pointers */
    addq    $8, %rcx            /* tmp_ptr += 8 */
    addq    %r10, %rsi          /* B_row_ptr += n8 */
    addq    $8, %r9             /* y_ptr += 8 */

    /* Decrement row counter */
    decq    %r11
    jnz     pass2_outer

    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    popq    %r13
    popq    %r12
    ret

.size gesummv, .-gesummv
