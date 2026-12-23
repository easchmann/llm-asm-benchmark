/* double dot(long n, const double *x, const double *y)
 * System V AMD64 ABI:
 *   n -> %rdi, x -> %rsi, y -> %rdx, return value -> %xmm0
 *
 * Computes sum_{i=0}^{n-1} x[i] * y[i] in strict sequential order.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    xorpd   %xmm0, %xmm0            /* acc = 0.0 */
    xorq    %rax, %rax              /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: return 0.0 */

.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    /* xmm1 = x[i] */
    mulsd   (%rdx,%rax,8), %xmm1    /* xmm1 = x[i] * y[i] */
    addsd   %xmm1, %xmm0            /* acc += product */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size   dot, .-dot

    /* Mark the stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
