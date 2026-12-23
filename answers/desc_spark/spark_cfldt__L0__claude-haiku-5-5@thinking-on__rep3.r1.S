/* double spark_cfldt(long n, const double *q, double dx, double cfl)
   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */

        .section .rodata
        .align 8
.LC_one:
        .double 1.0
.LC_absmask:
        .quad 0x7FFFFFFFFFFFFFFF
.LC_dblmax:
        .quad 0x7FEFFFFFFFFFFFFF

        .text
        .globl spark_cfldt
        .type  spark_cfldt, @function
spark_cfldt:
        /* xmm2 = inv = 1.0 / dx */
        movsd   .LC_one(%rip), %xmm2
        divsd   %xmm0, %xmm2

        /* xmm3 = maxrate = 0.0 */
        xorpd   %xmm3, %xmm3

        /* xmm4 = absolute value mask */
        movq    .LC_absmask(%rip), %xmm4

        /* xmm1 = cfl (already there) */

        xor     %ecx, %ecx              /* i = 0 */
        test    %rdi, %rdi
        jle     .Lfinal

.Lloop:
        /* u = |c[VELX]|, offset 8 */
        movsd   8(%rsi), %xmm5
        andpd   %xmm4, %xmm5

        /* s = sqrt(c[GAMC] * c[PRES] / c[DENS]) */
        movsd   40(%rsi), %xmm6         /* GAMC, index 5 */
        mulsd   32(%rsi), %xmm6         /* * PRES, index 4 */
        divsd   (%rsi), %xmm6           /* / DENS, index 0 */
        sqrtsd  %xmm6, %xmm6

        /* rate = (u + s) * inv */
        addsd   %xmm6, %xmm5
        mulsd   %xmm2, %xmm5

        /* if (rate * cfl > maxrate * cfl) maxrate = rate */
        movapd  %xmm5, %xmm6
        mulsd   %xmm1, %xmm6            /* rate * cfl */
        movapd  %xmm3, %xmm7
        mulsd   %xmm1, %xmm7            /* maxrate * cfl */
        comisd  %xmm7, %xmm6            /* flags from xmm6 vs xmm7 */
        jbe     .Lnext                  /* <= or unordered: no update */
        movapd  %xmm5, %xmm3

.Lnext:
        add     $56, %rsi               /* next cell: 7 doubles */
        inc     %rcx
        cmp     %rdi, %rcx
        jb      .Lloop

.Lfinal:
        /* if (maxrate != 0.0) return cfl / maxrate; else return DBL_MAX */
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm3
        jp      .Lnonzero               /* unordered (NaN): treat as != 0 */
        je      .Lzero
.Lnonzero:
        movapd  %xmm1, %xmm0
        divsd   %xmm3, %xmm0            /* cfl / maxrate */
        ret

.Lzero:
        movq    .LC_dblmax(%rip), %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
