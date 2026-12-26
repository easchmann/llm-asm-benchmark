    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* System V AMD64: n in %rdi, x in %rsi, result in %xmm0 */
    xorpd   %xmm1, %xmm1            /* s = 0.0 */
    testq   %rdi, %rdi
    jle     .Lnrm2_done             /* n <= 0 -> return sqrt(0.0) = 0.0 */

    xorq    %rax, %rax              /* i = 0 */
    movq    %rdi, %rdx              /* keep n in %rdx */

.Lnrm2_loop:
    movsd   (%rsi,%rax,8), %xmm2    /* t = x[i] */
    mulsd   %xmm2, %xmm2            /* t = x[i] * x[i] */
    addsd   %xmm2, %xmm1            /* s = s + t */
    addq    $1, %rax                /* i++ */
    cmpq    %rdx, %rax
    jl      .Lnrm2_loop

.Lnrm2_done:
    sqrtsd  %xmm1, %xmm0            /* return sqrt(s) */
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
