    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
    .align  16
spark_cfldt:
    /* xmm0 = dx, xmm1 = cfl */
    xorpd   xmm2, xmm2              /* maxrate = 0 */
    movsd   xmm3, xmm0              /* save dx */
    movsd   xmm5, one(%rip)         /* 1.0 */
    divsd   xmm5, xmm3              /* xmm5 = inv_dx = 1.0 / dx */
    movapd  xmm7, absmask(%rip)     /* |x| mask */
    lea     rdx, [rsi + rdi*8]      /* q + 8*n */
    lea     rdx, [rdx + rdx*6]      /* q + 56*n  (end pointer) */
    mov     rax, rsi                /* cell pointer */

.Lloop:
    /* |vx| */
    movsd   xmm4, [rax + 8]         /* vx */
    andpd   xmm4, xmm7              /* |vx| */
    /* cs = sqrt(gamma * p / rho) */
    movsd   xmm6, [rax + 40]        /* gamma */
    mulsd   xmm6, [rax + 32]        /* gamma * p */
    divsd   xmm6, [rax]             /* / rho */
    sqrtsd  xmm6, xmm6              /* sqrt */
    /* rate = (|vx| + cs) * inv_dx */
    addsd   xmm4, xmm6
    mulsd   xmm4, xmm5
    maxsd   xmm2, xmm4              /* maxrate = max(maxrate, rate) */
    add     rax, 56
    cmp     rax, rdx
    jb      .Lloop

    /* if maxrate != 0 -> cfl / maxrate, else DBL_MAX */
    xorpd   xmm6, xmm6
    comisd  xmm6, xmm2              /* compares maxrate (Intel dst) with 0 */
    ja      .Ldiv
    movsd   xmm0, dbl_max(%rip)
    ret
.Ldiv:
    divsd   xmm1, xmm2
    movsd   xmm0, xmm1
    ret

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff, 0x0000000000000000
one:
    .double 1.0
dbl_max:
    .quad 0x7fefffffffffffff        /* DBL_MAX */
