/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = x, %rdx = y
 *   return value in %xmm0
 *
 * Scalar SSE2 with one accumulator, so the summation order matches
 * the reference loop exactly (no reassociation, no FMA contraction).
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    xorpd   %xmm0, %xmm0            /* s = 0.0 */
    xorq    %rax, %rax              /* i = 0 */

.Lloop:
    cmpq    %rdi, %rax              /* if (i >= n) break */
    jge     .Ldone

    movsd   (%rsi,%rax,8), %xmm1    /* xmm1 = x[i] */
    mulsd   (%rdx,%rax,8), %xmm1    /* xmm1 = x[i] * y[i] */
    addsd   %xmm1, %xmm0            /* s += product */

    incq    %rax                    /* i++ */
    jmp     .Lloop

.Ldone:
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
