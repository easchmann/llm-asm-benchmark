#include <stddef.h>

/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Computes y = alpha * A * x + beta * B * x
 * A, B: n x n matrices (row-major)
 * tmp: scratch space of size n
 * x, y: vectors of size n
 */
.section .text
.balign 32
.globl gesummv
.type gesummv, @function
gesummv:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   rdi = n
     *   xmm0 = alpha
     *   xmm1 = beta
     *   rsi = A
     *   rdx = B
     *   rcx = tmp
     *   r8  = x
     *   r9  = y
     */

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx            /* n */
    movq    %rsi, %r12            /* A */
    movq    %rdx, %r13            /* B */
    movq    %rcx, %r14            /* tmp */
    movq    %r8,  %r15            /* x */
    /* y stays in %r9 */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd %xmm0, %ymm2     /* alpha */
    vbroadcastsd %xmm1, %ymm3     /* beta */

    /* Compute n4 = n & ~3 (largest multiple of 4 <= n) */
    movq    %rbx, %rax
    andq    $-4, %rax             /* n4 */

    /* Stride between rows in bytes: n * 8 */
    leaq    (%rbx,%rbx,4), %r10   /* %r10 = n*5? Wait: n*8 = n*4*2? Better: leaq (%rbx,%rbx,3), %r10? Actually 8 = 2*4, so n*8 = n*4*2.
     * Let's compute correctly: n * 8 = n << 3.
     * leaq (%rbx,%rbx,4) gives 5*n. We need 8*n.
     * Use: leaq (%rbx,%rbx,2), %r10  -> 3*n. Not 8.
     * Use: leaq (,%rbx,8), %r10    -> 8*n. This is best.
     */
    leaq    (,%rbx,8), %r10       /* stride = n * 8 */

    /* ------------------------------------------------------------------
     * Step 1: Compute tmp = A * x
     * ------------------------------------------------------------------ */
    movq    %r12, %rsi            /* row pointer for A */
    xorq    %rdi, %rdi            /* i = 0 */
.L_loop_A_outer:
    cmpq    %rbx, %rdi
    jge     .L_end_A_outer

    vxorpd  %ymm4, %ymm4, %ymm4   /* accumulator = 0 */
    xorq    %rcx, %rcx            /* j = 0 */

    /* Vectorized inner loop (step 4) */
.L_loop_A_inner_vec:
    cmpq    %rax, %rcx
    jge     .L_end_A_inner_vec

    vmovapd (%rsi,%rcx,8), %ymm5          /* load 4 elements of A */
    vmovapd (%r15,%rcx,8), %ymm6          /* load 4 elements of x */
    vfmadd231pd %ymm5, %ymm6, %ymm4       /* acc += A * x */

    addq    $4, %rcx
    jmp     .L_loop_A_inner_vec
.L_end_A_inner_vec:

    /* Horizontal sum of the 4 partial sums in ymm4 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    /* xmm4[63:0] now holds the sum */

    /* Scalar cleanup for remaining columns */
.L_loop_A_inner_scalar:
    cmpq    %rbx, %rcx
    jge     .L_end_A_inner_scalar

    vmovsd  (%rsi,%rcx,8), %xmm5          /* A[i][j] */
    vmovsd  (%r15,%rcx,8), %xmm6          /* x[j] */
    vmulsd  %xmm6, %xmm5, %xmm5           /* A[i][j] * x[j] */
    vaddsd  %xmm5, %xmm4, %xmm4           /* accumulate */

    incq    %rcx
    jmp     .L_loop_A_inner_scalar
.L_end_A_inner_scalar:

    vmovsd  %xmm4, (%r14,%rdi,8)          /* tmp[i] = sum */

    incq    %rdi
    addq    %r10, %rsi                    /* advance to next row of A */
    jmp     .L_loop_A_outer
.L_end_A_outer:

    /* ------------------------------------------------------------------
     * Step 2: Scale tmp by alpha (tmp = alpha * tmp)
     * ------------------------------------------------------------------ */
    xorq    %rdi, %rdi            /* i = 0 */
.L_loop_scale_vec:
    cmpq    %rax, %rdi
    jge     .L_end_scale_vec

    vmovapd (%r14,%rdi,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4   /* multiply by alpha */
    vmovapd %ymm4, (%r14,%rdi,8)

    addq    $4, %rdi
    jmp     .L_loop_scale_vec
.L_end_scale_vec:

.L_loop_scale_scalar:
    cmpq    %rbx, %rdi
    jge     .L_end_scale_scalar

    vmovsd  (%r14,%rdi,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4   /* xmm2 holds alpha (broadcast) */
    vmovsd  %xmm4, (%r14,%rdi,8)

    incq    %rdi
    jmp     .L_loop_scale_scalar
.L_end_scale_scalar:

    /* ------------------------------------------------------------------
     * Step 3: Compute y = tmp + beta * (B * x)
     * ------------------------------------------------------------------ */
    movq    %r13, %rdx            /* row pointer for B */
    xorq    %rdi, %rdi            /* i = 0 */
.L_loop_B_outer:
    cmpq    %rbx, %rdi
    jge     .L_end_B_outer

    vxorpd  %ymm4, %ymm4, %ymm4   /* accumulator = 0 */
    xorq    %rcx, %rcx            /* j = 0 */

    /* Vectorized inner loop */
.L_loop_B_inner_vec:
    cmpq    %rax, %rcx
    jge     .L_end_B_inner_vec

    vmovapd (%rdx,%rcx,8), %ymm5          /* load 4 elements of B */
    vmovapd (%r15,%rcx,8), %ymm6          /* load 4 elements of x */
    vfmadd231pd %ymm5, %ymm6, %ymm4       /* acc += B * x */

    addq    $4, %rcx
    jmp     .L_loop_B_inner_vec
.L_end_B_inner_vec:

    /* Horizontal sum */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

    /* Scalar cleanup */
.L_loop_B_inner_scalar:
    cmpq    %rbx, %rcx
    jge     .L_end_B_inner_scalar

    vmovsd  (%rdx,%rcx,8), %xmm5          /* B[i][j] */
    vmovsd  (%r15,%rcx,8), %xmm6          /* x[j] */
    vmulsd  %xmm6, %xmm5, %xmm5           /* B[i][j] * x[j] */
    vaddsd  %xmm5, %xmm4, %xmm4           /* accumulate */

    incq    %rcx
    jmp     .L_loop_B_inner_scalar
.L_end_B_inner_scalar:

    /* xmm4 holds (B*x)_i. Scale by beta and add tmp[i]. */
    vmulsd  %xmm3, %xmm4, %xmm4           /* multiply by beta */
    vaddsd  (%r14,%rdi,8), %xmm4, %xmm4   /* add tmp[i] */
    vmovsd  %xmm4, (%r9,%rdi,8)           /* store to y[i] */

    incq    %rdi
    addq    %r10, %rdx                    /* advance to next row of B */
    jmp     .L_loop_B_outer
.L_end_B_outer:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
