/* double dot(long n, const double *x, const double *y);
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = x, %rdx = y, result in %xmm0
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    xorpd   %xmm0, %xmm0            /* s = 0.0 */
    xorq    %rax, %rax              /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: return 0.0 (n >= 1 per spec) */

.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    /* t = x[i] */
    mulsd   (%rdx,%rax,8), %xmm1    /* t = t * y[i] */
    addsd   %xmm1, %xmm0            /* s = s + t */
    incq    %rax                    /* i++ */
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
