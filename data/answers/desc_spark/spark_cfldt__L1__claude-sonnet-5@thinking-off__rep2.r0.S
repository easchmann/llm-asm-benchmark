/* call-id: 293886 */
#include <float.h>

.text
.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    testq   %rdi, %rdi
    jle     .Lempty

    movsd   %xmm0, %xmm8      /* save dx */
    movsd   %xmm1, %xmm9      /* save cfl */

    movsd   .Lone(%rip), %xmm10
    divsd   %xmm8, %xmm10     /* xmm10 = 1/dx */

    xorpd   %xmm2, %xmm2      /* maxrate = 0 */
    xorq    %rax, %rax        /* index i */

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    movq    %rax, %rcx
    imulq   $7, %rcx, %rcx
    leaq    (%rsi,%rcx,8), %rdx

    movsd   0(%rdx), %xmm3    /* rho */
    movsd   8(%rdx), %xmm4    /* u */
    movsd   32(%rdx), %xmm5   /* p */
    movsd   40(%rdx), %xmm6   /* gamma */

    mulsd   %xmm5, %xmm6      /* gamma*p */
    divsd   %xmm3, %xmm6      /* gamma*p/rho */
    sqrtsd  %xmm6, %xmm6      /* sqrt(...) */

    /* |u| */
    andpd   .Labsmask(%rip), %xmm4

    addsd   %xmm6, %xmm4      /* |u| + sqrt(...) */
    mulsd   %xmm10, %xmm4     /* * (1/dx) */

    maxsd   %xmm4, %xmm2      /* maxrate = max(maxrate, rate) */

    incq    %rax
    jmp     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm2, %xmm0
    je      .Lzero            /* maxrate == 0 */

    movsd   %xmm9, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero:
.Lempty:
    movsd   .Ldblmax(%rip), %xmm0
    ret

.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 8
.Lone:
    .double 1.0

.align 8
.Ldblmax:
    .double 1.7976931348623157e+308

.size spark_cfldt, .-spark_cfldt
