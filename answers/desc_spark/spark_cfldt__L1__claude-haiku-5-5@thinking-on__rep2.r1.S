/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * q: 7 doubles per cell: rho, u, v, w, p, gamma, e
 * Returns cfl / max_i((|u_i| + sqrt(gamma_i*p_i/rho_i)) * (1/dx)),
 * or DBL_MAX if the maximum rate is zero.
 *
 * Args (SysV): rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 */

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
        .double 1.0
.Ldblmax:
        .quad 0x7fefffffffffffff

        .text
        .globl spark_cfldt
        .type  spark_cfldt, @function
spark_cfldt:
        movapd  %xmm1, %xmm6            /* xmm6 = cfl (preserved) */
        movsd   .Lone(%rip), %xmm2
        divsd   %xmm0, %xmm2            /* xmm2 = 1/dx */
        movapd  .Labsmask(%rip), %xmm4  /* xmm4 = |.| mask */
        xorpd   %xmm3, %xmm3            /* xmm3 = maxrate = 0.0 */

        test    %rdi, %rdi
        jz      .Lfinal

        mov     %rsi, %rax              /* rax = current cell pointer */
        mov     %rdi, %rcx              /* rcx = remaining cells */
.Lloop:
        movsd   8(%rax), %xmm0          /* u */
        andpd   %xmm4, %xmm0            /* |u| */

        movsd   32(%rax), %xmm1         /* p */
        movsd   40(%rax), %xmm5         /* gamma */
        mulsd   %xmm5, %xmm1            /* gamma * p */
        movsd   (%rax), %xmm5           /* rho */
        divsd   %xmm5, %xmm1            /* gamma * p / rho */
        sqrtsd  %xmm1, %xmm1            /* sound speed */

        addsd   %xmm1, %xmm0            /* |u| + c */
        mulsd   %xmm2, %xmm0            /* rate = (|u| + c) * (1/dx) */

        /* if (rate > maxrate) maxrate = rate
           maxsd dst,src gives dst = max(dst, src) */
        maxsd   %xmm3, %xmm0
        movapd  %xmm0, %xmm3

        add     $56, %rax
        dec     %rcx
        jnz     .Lloop

.Lfinal:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm3            /* compare maxrate with 0 */
        jp      .Lnonzero               /* unordered (NaN): treat as nonzero */
        jne     .Lnonzero
        movsd   .Ldblmax(%rip), %xmm0   /* maxrate == 0 -> DBL_MAX */
        ret
.Lnonzero:
        movapd  %xmm6, %xmm0            /* cfl */
        divsd   %xmm3, %xmm0            /* cfl / maxrate */
        ret
        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
