/* call-id: 766174 */
    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    testq   %rdi, %rdi
    jle     .Lzero_n

    vmovsd  %xmm0, -8(%rsp)      /* save dx */
    vmovsd  %xmm1, -16(%rsp)     /* save cfl */

    vxorpd  %xmm2, %xmm2, %xmm2  /* maxrate = 0 */
    xorq    %rax, %rax           /* i = 0 */
    movq    %rsi, %rcx           /* q pointer */

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    /* load fields: rho=0, u=1, v=2, w=3, p=4, gamma=5, e=6 */
    vmovsd  (%rcx), %xmm3        /* rho */
    vmovsd  8(%rcx), %xmm4       /* u */
    vmovsd  32(%rcx), %xmm5      /* p */
    vmovsd  40(%rcx), %xmm6      /* gamma */

    vmulsd  %xmm5, %xmm6, %xmm7  /* gamma*p */
    vdivsd  %xmm3, %xmm7, %xmm7  /* gamma*p/rho */
    vsqrtsd %xmm7, %xmm7, %xmm7  /* sqrt(...) */

    vandpd  .Labsmask(%rip), %xmm4, %xmm4  /* |u| */
    vaddsd  %xmm7, %xmm4, %xmm4  /* |u| + sqrt(...) */

    vmovsd  -8(%rsp), %xmm8       /* dx */
    vdivsd  %xmm8, %xmm4, %xmm4   /* rate = (|u|+sqrt)/dx */

    vmaxsd  %xmm4, %xmm2, %xmm2   /* maxrate = max(maxrate, rate) */

    addq    $56, %rcx
    incq    %rax
    jmp     .Lloop

.Ldone:
    vxorpd  %xmm9, %xmm9, %xmm9
    vucomisd %xmm9, %xmm2
    je      .Lmaxzero

    vmovsd  -16(%rsp), %xmm1
    vdivsd  %xmm2, %xmm1, %xmm0
    ret

.Lmaxzero:
    movq    $0x7FEFFFFFFFFFFFFF, %rax
    vmovq   %rax, %xmm0
    ret

.Lzero_n:
    movq    $0x7FEFFFFFFFFFFFFF, %rax
    vmovq   %rax, %xmm0
    ret

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
