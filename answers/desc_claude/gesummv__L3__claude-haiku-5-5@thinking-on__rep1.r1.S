/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 argument registers:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
 *   rcx = tmp (unused), r8 = x, r9 = y
 *
 * Uses only SSE2 scalar double-precision instructions.
 * tmp is not needed: both row dot products are accumulated in one pass.
 * Callee-saved registers (r12, r13, r14) are preserved.
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push    %r12
    push    %r13
    push    %r14

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r10              /* r10 = n                       */
    xor     %r11, %r11              /* r11 = i = 0                   */

.Louter:
    mov     %r11, %rax
    imul    %r10, %rax              /* rax = i*n                     */
    lea     (%rsi,%rax,8), %r12     /* r12 = &A[i][0]                */
    lea     (%rdx,%rax,8), %r13     /* r13 = &B[i][0]                */

    xorpd   %xmm2, %xmm2            /* xmm2 = sum_j A[i][j]*x[j]     */
    xorpd   %xmm3, %xmm3            /* xmm3 = sum_j B[i][j]*x[j]     */
    xor     %r14, %r14              /* r14 = j = 0                   */

.Linner:
    movsd   (%r8,%r14,8), %xmm4     /* xmm4 = x[j]                   */

    movsd   (%r12,%r14,8), %xmm5    /* xmm5 = A[i][j]                */
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2

    movsd   (%r13,%r14,8), %xmm6    /* xmm6 = B[i][j]                */
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3

    add     $1, %r14
    cmp     %r10, %r14
    jl      .Linner

    mulsd   %xmm0, %xmm2            /* xmm2 = alpha * (A x)[i]       */
    mulsd   %xmm1, %xmm3            /* xmm3 = beta  * (B x)[i]       */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r11,8)     /* y[i] = xmm2                   */

    add     $1, %r11
    cmp     %r10, %r11
    jl      .Louter

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
