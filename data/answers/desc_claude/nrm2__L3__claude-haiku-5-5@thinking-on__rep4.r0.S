/* nrm2: Euclidean norm of a vector of n doubles.
 * double nrm2(long n, const double *x)
 *
 * rdi = n, rsi = x, result returned in xmm0.
 * Uses four independent scalar SSE2 accumulators for the main loop,
 * then a scalar tail loop. No calls are made.
 */

    .text
    .globl nrm2
    .type  nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0            /* acc0 */
    xorpd   %xmm1, %xmm1            /* acc1 */
    xorpd   %xmm2, %xmm2            /* acc2 */
    xorpd   %xmm3, %xmm3            /* acc3 */

    xorq    %rax, %rax              /* index i = 0 */
    movq    %rdi, %rcx              /* remaining = n */

    cmpq    $4, %rcx
    jl      .Ltail

.Lloop4:
    movsd   0(%rsi,%rax,8), %xmm4
    movsd   8(%rsi,%rax,8), %xmm5
    movsd   16(%rsi,%rax,8), %xmm6
    movsd   24(%rsi,%rax,8), %xmm7
    mulsd   %xmm4, %xmm4
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm2
    addsd   %xmm7, %xmm3
    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lloop4

.Ltail:
    testq   %rcx, %rcx
    jle     .Ldone
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    incq    %rax
    decq    %rcx
    jmp     .Ltail

.Ldone:
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret

    .size  nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
