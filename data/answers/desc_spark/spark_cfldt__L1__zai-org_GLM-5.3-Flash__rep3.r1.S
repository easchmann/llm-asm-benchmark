    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
    .align  16
spark_cfldt:
    /* %rdi = n, %rsi = q, %xmm0 = dx, %xmm1 = cfl */
    xorpd   %xmm2, %xmm2                  /* maxrate = 0.0 */
    xorl    %eax, %eax                    /* byte offset within q */
    mov     %rdi, %rdx                    /* copy n as loop counter */
    movsd   .Lone(%rip), %xmm5
    divsd   %xmm0, %xmm5                  /* xmm5 = 1.0 / dx */
    movapd  .Labsmask(%rip), %xmm7        /* |x| mask */

.Lloop:
    /* |vx| */
    movsd   8(%rsi,%rax), %xmm4           /* q[7*i + 1] = x-velocity */
    andpd   %xmm7, %xmm4                  /* |vx| */
    /* cs = sqrt(gamma * p / rho) */
    movsd   40(%rsi,%rax), %xmm6          /* q[7*i + 5] = gamma */
    mulsd   32(%rsi,%rax), %xmm6          /* gamma * p */
    divsd   (%rsi,%rax), %xmm6            /* / rho */
    sqrtsd  %xmm6, %xmm6                  /* sound speed */
    /* rate = (|vx| + cs) * (1 / dx) */
    addsd   %xmm6, %xmm4
    mulsd   %xmm5, %xmm4
    maxsd   %xmm4, %xmm2                  /* maxrate = max(maxrate, rate) */
    add     $56, %rax                     /* next cell */
    sub     $1, %rdx
    jne     .Lloop

    /* if maxrate != 0 -> cfl / maxrate, else DBL_MAX */
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm2                  /* compare maxrate with 0.0 */
    jne     .Ldiv
    movsd   .Ldblmax(%rip), %xmm0         /* maxrate == 0: return DBL_MAX */
    ret
.Ldiv:
    divsd   %xmm2, %xmm1                  /* xmm1 = cfl / maxrate */
    movsd   %xmm1, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x0000000000000000
.Lone:
    .double 1.0
.Ldblmax:
    .quad   0x7fefffffffffffff            /* DBL_MAX */
