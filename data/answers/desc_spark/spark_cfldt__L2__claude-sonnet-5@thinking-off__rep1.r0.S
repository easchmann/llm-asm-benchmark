    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    testq   %rdi, %rdi
    jle     .Lempty

    vmovsd  %xmm0, -8(%rsp)     /* save dx */
    vmovsd  %xmm1, -16(%rsp)    /* save cfl */

    vmovsd  -8(%rsp), %xmm2
    vmovsd  %xmm2, %xmm2, %xmm2
    movq    $1, %rax
    vcvtsi2sd %rax, %xmm3, %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3   /* xmm3 = lambda = 1/dx */

    vxorpd  %xmm4, %xmm4, %xmm4   /* Rstar = 0 */

    xorq    %rcx, %rcx            /* i = 0 */
    leaq    (%rsi), %r8           /* pointer */

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* load rho, u, p, gamma from q[7*i + ...] */
    vmovsd  0(%r8), %xmm5    /* rho */
    vmovsd  8(%r8), %xmm6    /* u */
    vmovsd  32(%r8), %xmm7   /* p */
    vmovsd  40(%r8), %xmm8   /* gamma */

    vmulsd  %xmm7, %xmm8, %xmm9   /* gamma*p */
    vdivsd  %xmm5, %xmm9, %xmm9   /* a2 = gamma*p/rho */
    vsqrtsd %xmm9, %xmm9, %xmm9   /* sqrt(a2) */

    vandpd  .Labsmask(%rip), %xmm6, %xmm10  /* |u| */
    vaddsd  %xmm9, %xmm10, %xmm10           /* s = |u| + sqrt(a2) */

    vmulsd  %xmm3, %xmm10, %xmm10  /* R_i = s * lambda */

    /* if cfl*R_i > cfl*R*  i.e. R_i > R* (cfl positive) -> update */
    vcomisd %xmm4, %xmm10
    jbe     .Lskip
    vmovsd  %xmm10, %xmm4
.Lskip:
    addq    $56, %r8
    incq    %rcx
    jmp     .Lloop

.Ldone:
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm4
    jne     .Lnonzero

    /* Rstar == 0, return DBL_MAX */
    movq    $0x7FEFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm0
    ret

.Lnonzero:
    vmovsd  -16(%rsp), %xmm1    /* cfl */
    vdivsd  %xmm4, %xmm1, %xmm0
    ret

.Lempty:
    movq    $0x7FEFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
