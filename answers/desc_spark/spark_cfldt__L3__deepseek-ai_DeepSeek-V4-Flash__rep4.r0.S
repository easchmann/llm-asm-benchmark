/* spark_cfldt - compute CFL-limited timestep */
    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    /* Arguments:
     *   rdi = n
     *   rsi = q
     *   xmm0 = dx
     *   xmm1 = cfl
     */

    /* Compute 1/dx in xmm2 */
    movsd   %xmm0, %xmm2         /* dx */
    movsd   .Lone(%rip), %xmm3   /* 1.0 */
    divsd   %xmm2, %xmm3         /* 1/dx */
    movsd   %xmm3, %xmm2         /* keep 1/dx in xmm2 */

    /* Initialize max rate = 0.0 in xmm4 */
    xorps   %xmm4, %xmm4

    /* Loop over n cells */
    xor     %rax, %rax           /* i = 0 */
.Lloop:
    cmp     %rdi, %rax
    jge     .Ldone

    /* Load the 7 doubles of cell i into registers */
    lea     (%rsi, %rax, 8), %rcx   /* base pointer for cell i */
    /* density at offset 0 */
    movsd   0(%rcx), %xmm5
    /* x-velocity at offset 1 */
    movsd   8(%rcx), %xmm6
    /* pressure at offset 4 */
    movsd   32(%rcx), %xmm7
    /* gamma at offset 5 */
    movsd   40(%rcx), %xmm8

    /* Compute gamma * pressure / density */
    mulsd   %xmm7, %xmm8         /* gamma * pressure */
    divsd   %xmm5, %xmm8         /* (gamma * pressure) / density */

    /* sqrt of that */
    sqrtsd  %xmm8, %xmm8         /* sound speed */

    /* add absolute x-velocity */
    movsd   %xmm6, %xmm9
    andpd   .Labsmask(%rip), %xmm9   /* absolute value */
    addsd   %xmm9, %xmm8         /* |vx| + c_s */

    /* multiply by 1/dx */
    mulsd   %xmm2, %xmm8         /* rate */

    /* update max */
    maxsd   %xmm8, %xmm4

    /* next i */
    inc     %rax
    jmp     .Lloop

.Ldone:
    /* Check if max rate is zero */
    xorps   %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jp      .Lzero            /* if NaN -> not zero? but we don't expect it */
    je      .Lzero

    /* result = cfl / max_rate */
    movsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    ret

.Lzero:
    /* return DBL_MAX */
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .section .rodata
.align 8
.Lone:      .double 1.0
.align 16
.Labsmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
.Ldblmax:  .double 1.7976931348623157e+308   /* DBL_MAX */
    .size spark_cfldt, .-spark_cfldt
