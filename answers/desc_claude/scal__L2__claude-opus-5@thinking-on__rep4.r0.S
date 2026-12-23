/* scal: x = a * x, x has n elements (doubles)
 * void scal(long n, double a, double *x)
 *   n  -> %rdi
 *   a  -> %xmm0
 *   x  -> %rsi
 * call-id: 866585
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Lret                   /* nothing to do (n < 1) */

    vbroadcastsd %xmm0, %ymm1       /* ymm1 = [a,a,a,a] */
    xorq    %rax, %rax              /* i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    leaq    -16(%rdi), %rdx         /* last valid start index for a 16-block */
    cmpq    %rdx, %rax
    jg      .L4_check

    .p2align 4
.L16:
    vmulpd    (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2,   (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %rdx, %rax
    jle     .L16

.L4_check:
    /* ---- 4 doubles per iteration ---- */
    leaq    -4(%rdi), %rdx
    cmpq    %rdx, %rax
    jg      .L1_check

    .p2align 4
.L4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jle     .L4

.L1_check:
    /* ---- scalar tail ---- */
    cmpq    %rdi, %rax
    jge     .Lout

    .p2align 4
.L1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .L1

.Lout:
    vzeroupper
.Lret:
    ret
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
