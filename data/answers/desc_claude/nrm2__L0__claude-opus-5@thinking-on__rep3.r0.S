/* nrm2: double nrm2(long n, const double *x)
 *   returns sqrt(sum_{i<n} x[i]*x[i])
 *
 * The summation is performed strictly in increasing index order with a
 * single accumulator, so the result is bit-identical to the reference C
 * code (no reassociation).  The loop is unrolled by 4 so that the loads
 * and multiplies run ahead of the serial addsd dependency chain.
 *
 * System V AMD64: n -> %rdi, x -> %rsi, result -> %xmm0
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
    .align  16
nrm2:
    xorpd   %xmm0, %xmm0            /* s = 0.0 */
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0 -> sqrt(0.0) = 0.0 */

    xorl    %eax, %eax              /* i = 0 */
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* rcx = n & ~3 */
    jz      .Ltail

    .align  16
.Lloop4:
    movsd   (%rsi,%rax,8),   %xmm1
    movsd   8(%rsi,%rax,8),  %xmm2
    movsd   16(%rsi,%rax,8), %xmm3
    movsd   24(%rsi,%rax,8), %xmm4
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone

    .align  16
.Lloop1:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
