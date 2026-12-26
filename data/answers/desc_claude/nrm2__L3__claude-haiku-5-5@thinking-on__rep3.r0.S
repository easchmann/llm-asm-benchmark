/* double nrm2(long n, const double *x)
 * Returns sqrt(sum_{i=0}^{n-1} x[i]^2) in %xmm0.
 *
 * System V AMD64 ABI:
 *   %rdi = n
 *   %rsi = x
 *   result in %xmm0
 *
 * Uses SSE2 scalar double arithmetic and the sqrtsd instruction, so it
 * makes no external calls. Four independent accumulators hide addsd
 * latency. The sum of squares is not scaled, so inputs whose squares
 * overflow or underflow double precision will give inaccurate results.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0            /* acc0 = 0 */
    xorpd   %xmm1, %xmm1            /* acc1 = 0 */
    xorpd   %xmm2, %xmm2            /* acc2 = 0 */
    xorpd   %xmm3, %xmm3            /* acc3 = 0 */

    testq   %rdi, %rdi
    jle     .Lfinish                /* n <= 0: result is 0 */

    movq    %rdi, %rdx
    andq    $-4, %rdx               /* rdx = n rounded down to multiple of 4 */
    xorl    %eax, %eax              /* i = 0 */
    jmp     .Lmain_check

    /* Main loop: process 4 elements per iteration */
.Lmain:
    movsd   (%rsi,%rax,8), %xmm4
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

.Lmain_check:
    cmpq    %rdx, %rax
    jb      .Lmain

    /* Tail loop: remaining n mod 4 elements */
.Ltail_check:
    cmpq    %rdi, %rax
    jge     .Lcombine

    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    addq    $1, %rax
    jmp     .Ltail_check

    /* Combine the four accumulators */
.Lcombine:
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

.Lfinish:
    sqrtsd  %xmm0, %xmm0            /* xmm0 = sqrt(sum of squares) */
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
