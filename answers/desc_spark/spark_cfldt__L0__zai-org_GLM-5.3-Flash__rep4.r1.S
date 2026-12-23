/*
 * spark_cfldt - stable timestep from CFL condition for a hydro grid
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V AMD64 calling convention:
 *   rdi   = n            (number of cells, >= 1)
 *   rsi   = q            (7 doubles per cell: dens, velx, vely, velz, pres, gamc, rhoe)
 *   xmm0  = dx           (> 0)
 *   xmm1  = cfl          (> 0)
 *   return in xmm0
 *
 * GNU assembler, AT&T syntax, x86-64 Linux (SSE2 only, no external calls).
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
        .p2align 4
spark_cfldt:
        /* xmm6 = maxrate = 0.0 */
        pxor    %xmm6, %xmm6

        /* xmm5 = cfl */
        movapd  %xmm1, %xmm5

        /* inv = 1.0 / dx */
        movsd   .Lone(%rip), %xmm2
        divsd   %xmm0, %xmm2            /* xmm2 = 1.0 / dx */
        movapd  %xmm2, %xmm0            /* xmm0 = inv */

        /* guard (n is >= 1 by contract, but stay safe) */
        testq   %rdi, %rdi
        jle     .Lfinalize

        .p2align 4
.Lloop:
        /* u = abs(c[VELX]) */
        movsd   8(%rsi), %xmm2          /* velx (upper 64 bits of xmm2 are zeroed) */
        andpd   .Labsmask(%rip), %xmm2  /* u = |velx| */

        /* cs = sqrt(gamc * pres / dens) */
        movsd   40(%rsi), %xmm3         /* gamc */
        mulsd   32(%rsi), %xmm3         /* gamc * pres */
        divsd   0(%rsi), %xmm3          /* (gamc * pres) / dens */
        sqrtsd  %xmm3, %xmm3            /* sqrt of that */

        /* rate = (u + cs) * inv */
        addsd   %xmm2, %xmm3
        mulsd   %xmm0, %xmm3            /* xmm3 = rate */

        /* if (rate * cfl > maxrate * cfl) maxrate = rate; */
        /* comparison kept exactly as in the reference, including the */
        /* multiplication by cfl on both sides, for bit-exact behaviour */
        movapd  %xmm3, %xmm2
        mulsd   %xmm5, %xmm2            /* rate * cfl */
        movapd  %xmm6, %xmm4
        mulsd   %xmm5, %xmm4            /* maxrate * cfl */
        comisd  %xmm4, %xmm2
        jbe     .Lskip                  /* not strictly greater (or unordered): keep old */
        movapd  %xmm3, %xmm6            /* maxrate = rate */
.Lskip:
        addq    $56, %rsi               /* advance to next cell (7 doubles) */
        subq    $1, %rdi
        jne     .Lloop

.Lfinalize:
        /* return maxrate != 0.0 ? cfl / maxrate : DBL_MAX */
        pxor    %xmm2, %xmm2
        ucomisd %xmm2, %xmm6            /* compare maxrate with 0.0 */
        jne     .Ldiv                   /* ZF=0 -> maxrate != 0.0 */
        movsd   .Ldblmax(%rip), %xmm0   /* maxrate == 0.0 -> DBL_MAX */
        ret
.Ldiv:
        movapd  %xmm5, %xmm0            /* xmm0 = cfl */
        divsd   %xmm6, %xmm0            /* xmm0 = cfl / maxrate */
        ret
        .size   spark_cfldt, . - spark_cfldt

        .section .rodata
        .p2align 3
.Lone:
        .quad   0x3ff0000000000000      /* 1.0 (for the reciprocal of dx) */
.Ldblmax:
        .quad   0x7fefffffffffffff      /* DBL_MAX */

        .p2align 4                      /* andpd requires 16-byte alignment */
.Labsmask:
        .quad   0x7fffffffffffffff      /* sign-bit-clear mask for |velx| */
        .quad   0x7fffffffffffffff
