/* nrm2.S - Euclidean norm of a double vector: sqrt(sum(x[i]^2))
 *
 * double nrm2(long n, const double *x);
 *   rdi = n (n >= 1), rsi = x, result in xmm0.
 *
 * Uses only SSE2 (baseline for x86-64). Two packed accumulators
 * (xmm0, xmm1) process 4 elements per iteration, then a pair and a
 * scalar tail handle the remainder. Does not call any other function.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0          /* acc0 = {0, 0} */
    xorpd   %xmm1, %xmm1          /* acc1 = {0, 0} */
    xorl    %eax, %eax            /* i = 0 (element index) */
    movq    %rdi, %rdx            /* remaining = n */

    cmpq    $4, %rdx
    jb      .Lpair

.Lloop4:
    movupd  (%rsi,%rax,8), %xmm2
    movupd  16(%rsi,%rax,8), %xmm3
    mulpd   %xmm2, %xmm2
    mulpd   %xmm3, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    addq    $4, %rax
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lloop4

.Lpair:
    cmpq    $2, %rdx
    jb      .Ltail
    movupd  (%rsi,%rax,8), %xmm2
    mulpd   %xmm2, %xmm2
    addpd   %xmm2, %xmm0
    addq    $2, %rax
    subq    $2, %rdx

.Ltail:
    testq   %rdx, %rdx
    jz      .Ldone
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0

.Ldone:
    addpd   %xmm1, %xmm0          /* merge accumulators */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1         /* xmm1[0] = high lane of xmm0 */
    addsd   %xmm1, %xmm0          /* xmm0[0] = total sum of squares */
    sqrtsd  %xmm0, %xmm0          /* xmm0[0] = sqrt(total) */
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
