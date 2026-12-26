/* double dot(long n, const double *x, const double *y)
 *   rdi = n, rsi = x, rdx = y
 *   returns s in xmm0
 *
 * The accumulation is done strictly in index order with scalar SSE2,
 * so the result is bit-identical to the plain C loop.
 */

    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0          # s = 0.0
    testq   %rdi, %rdi            # guard (n >= 1 per contract)
    jle     .Ldone
    xorl    %eax, %eax            # i = 0
    .p2align 4
.Lloop:
    movsd   (%rsi,%rax,8), %xmm1  # xmm1 = x[i]
    mulsd   (%rdx,%rax,8), %xmm1  # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0          # s += x[i] * y[i]
    addq    $1, %rax              # i++
    cmpq    %rax, %rdi
    jne     .Lloop
.Ldone:
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
