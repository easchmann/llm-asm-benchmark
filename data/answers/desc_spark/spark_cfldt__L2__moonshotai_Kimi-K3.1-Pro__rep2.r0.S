        .section .rodata
        .p2align 4
.Labs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lone:
        .quad   0x3ff0000000000000       /* 1.0 */
.Ldbl_max:
        .quad   0x7fefffffffffffff       /* DBL_MAX */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        /* xmm2 = lambda = 1 / dx */
        movsd   .Lone(%rip), %xmm2
        divsd   %xmm0, %xmm2

        /* xmm3 = R*, initially zero; xmm6 = absolute-value mask */
        xorpd   %xmm3, %xmm3
        movapd  .Labs_mask(%rip), %xmm6

        .p2align 4
.Lcell_loop:
        /* xmm4 = |u| */
        movsd   8(%rsi), %xmm4
        andpd   %xmm6, %xmm4

        /* xmm7 = sqrt((gamma * p) / rho) + |u| */
        movsd   0(%rsi), %xmm5           /* rho */
        movsd   40(%rsi), %xmm7          /* gamma */
        mulsd   32(%rsi), %xmm7          /* gamma * p */
        divsd   %xmm5, %xmm7
        sqrtsd  %xmm7, %xmm7
        addsd   %xmm4, %xmm7

        /* xmm7 = R_i = s_i * lambda */
        mulsd   %xmm2, %xmm7

        /* Compare cfl * R_i with cfl * R*, preserving the stated order. */
        movapd  %xmm7, %xmm5
        mulsd   %xmm1, %xmm5             /* cfl * R_i */
        movapd  %xmm3, %xmm4
        mulsd   %xmm1, %xmm4             /* cfl * R* */
        ucomisd %xmm4, %xmm5
        jbe     .Lno_update              /* also handles unordered */
        movapd  %xmm7, %xmm3

.Lno_update:
        addq    $56, %rsi                /* seven doubles per cell */
        decq    %rdi
        jne     .Lcell_loop

        /* Return DBL_MAX for R* == 0, otherwise cfl / R*. */
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm3
        jp      .Lnonzero
        je      .Lzero

.Lnonzero:
        movapd  %xmm1, %xmm0
        divsd   %xmm3, %xmm0
        ret

.Lzero:
        movsd   .Ldbl_max(%rip), %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt
        .section .note.GNU-stack,"",@progbits
