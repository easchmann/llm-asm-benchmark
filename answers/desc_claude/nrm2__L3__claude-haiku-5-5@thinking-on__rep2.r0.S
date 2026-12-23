/* nrm2: Euclidean norm of a double vector.
 * double nrm2(long n, const double *x);
 * n in %rdi, x in %rsi, result in %xmm0.
 * Uses SSE2 only: four packed accumulators (8 doubles per iteration),
 * then a scalar tail. Makes no calls. */

    .text
    .globl nrm2
    .type  nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    xorq    %rax, %rax              /* i = 0 */
    movq    %rdi, %rcx
    andq    $-8, %rcx               /* rcx = n rounded down to multiple of 8 */

.Lloop8:
    cmpq    %rcx, %rax
    jae     .Ltail
    movupd  (%rsi,%rax,8),  %xmm4
    movupd  16(%rsi,%rax,8), %xmm5
    movupd  32(%rsi,%rax,8), %xmm6
    movupd  48(%rsi,%rax,8), %xmm7
    mulpd   %xmm4, %xmm4
    mulpd   %xmm5, %xmm5
    mulpd   %xmm6, %xmm6
    mulpd   %xmm7, %xmm7
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    addq    $8, %rax
    jmp     .Lloop8

.Ltail:
    cmpq    %rdi, %rax
    jae     .Lreduce
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    incq    %rax
    jmp     .Ltail

.Lreduce:
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           /* xmm1[0] = high lane of xmm0 */
    addsd   %xmm1, %xmm0            /* xmm0[0] = sum of squares */
    sqrtsd  %xmm0, %xmm0
    ret

    .size  nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
