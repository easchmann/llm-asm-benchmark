/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n     -> rdi
 *   alpha -> xmm0
 *   beta  -> xmm1
 *   A     -> rsi
 *   B     -> rdx
 *   tmp   -> rcx
 *   x     -> r8
 *   y     -> r9
 */
    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* r11 = n, r10 = row stride in bytes (n * 8) */
    movq  %rdi, %r11
    movq  %rdi, %r10
    shlq  $3, %r10

    /* rbp = current row of A, r14 = current row of B */
    movq  %rsi, %rbp
    movq  %rdx, %r14

    /* rcx walks tmp, r9 walks y, r8 keeps x base (restored each row) */
.Louter:
    /* start of row i: reset walking pointers and accumulators */
    movq  %rbp, %r12              /* walking pointer into A row   */
    movq  %r14, %r13              /* walking pointer into B row   */
    movq  %r8,  %r15              /* walking pointer into x       */
    pxor  %xmm2, %xmm2            /* accA = 0.0                   */
    pxor  %xmm3, %xmm3            /* accB = 0.0                   */
    movq  %r11, %rbx              /* j = n                        */

.Linner:
    movsd (%r12), %xmm4           /* A[i][j]  */
    movsd (%r13), %xmm5           /* B[i][j]  */
    movsd (%r15), %xmm6           /* x[j]     */
    mulsd %xmm6, %xmm4            /* A[i][j]*x[j] */
    mulsd %xmm6, %xmm5            /* B[i][j]*x[j] */
    addsd %xmm4, %xmm2            /* accA += ...  */
    addsd %xmm5, %xmm3            /* accB += ...  */
    addq  $8, %r12
    addq  $8, %r13
    addq  $8, %r15
    decq  %rbx
    jnz   .Linner

    /* y[i] = alpha * accA + beta * accB ; also store tmp[i] = accA */
    mulsd %xmm0, %xmm2            /* alpha * accA */
    mulsd %xmm1, %xmm3            /* beta  * accB */
    addsd %xmm3, %xmm2            /* alpha*accA + beta*accB */
    movsd %xmm2, (%rcx)           /* tmp[i]       */
    movsd %xmm2, (%r9)            /* y[i]         */

    /* advance per-row state */
    addq  $8, %rcx
    addq  $8, %r9
    addq  %r10, %rbp
    addq  %r10, %r14
    decq  %rdi
    jnz   .Louter

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size gesummv, .-gesummv
