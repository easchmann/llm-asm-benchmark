/* nrm2.S - Euclidean norm of a double vector
 *
 * double nrm2(long n, const double *x)
 *   s = 0
 *   for i in 0..n-1: s = s + x[i]*x[i]
 *   return sqrt(s)
 *
 * System V AMD64 ABI:
 *   %rdi = n
 *   %rsi = x
 *   return value in %xmm0
 */

    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0            # s = 0.0
    xorl    %eax, %eax              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0: s = 0, sqrt(0) = 0

.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    # xmm1 = x[i]
    mulsd   %xmm1, %xmm1            # xmm1 = x[i]*x[i]
    addsd   %xmm1, %xmm0            # s += x[i]*x[i]
    incq    %rax                    # i++
    cmpq    %rdi, %rax
    jl      .Lloop                  # while i < n

.Ldone:
    sqrtsd  %xmm0, %xmm0            # return sqrt(s)
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
