/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * SysV AMD64: n in rdi, q in rsi, dx in xmm0, cfl in xmm1, result in xmm0.
 *
 * Per cell i (base pointer c = q + 7*i):
 *   u    = |c[VELX]|
 *   rate = (u + sqrt(c[GAMC]*c[PRES]/c[DENS])) * inv
 *   if (rate*cfl > maxrate*cfl) maxrate = rate
 * return maxrate != 0.0 ? cfl/maxrate : DBL_MAX
 *
 * SSE2 only (baseline x86-64); no external calls.
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        movsd   .LC_one(%rip), %xmm8
        divsd   %xmm0, %xmm8            /* xmm8 = inv = 1.0 / dx            */

        pxor    %xmm11, %xmm11
        movapd  %xmm11, %xmm9           /* maxrate = 0.0                   */
        movapd  %xmm11, %xmm10          /* cmx = maxrate * cfl = 0.0       */
        movsd   .LC_abs(%rip), %xmm12   /* bit mask for |x|                */

        mov     %rdi, %rax
        shr     $2, %rax                /* number of 4-cell blocks         */
        and     $3, %rdi                /* remaining cells (0 .. 3)        */
        test    %rax, %rax
        jz      .Ltail

        .p2align 4
.Lloop4:
        /* ---------------- cell 0 (base + 0) ---------------- */
        movsd   8(%rsi), %xmm2          /* vx */
        andpd   %xmm12, %xmm2           /* u  = |vx| */
        movsd   40(%rsi), %xmm6         /* gamma */
        mulsd   32(%rsi), %xmm6         /* gamma * pres */
        divsd   0(%rsi), %xmm6          /* (gamma*pres) / dens */
        sqrtsd  %xmm6, %xmm6            /* sqrt(...) */
        addsd   %xmm6, %xmm2            /* u + sqrt(...) */
        mulsd   %xmm8, %xmm2            /* rate */
        movapd  %xmm2, %xmm6            /* copy */
        mulsd   %xmm1, %xmm6            /* rate * cfl */
        ucomisd %xmm10, %xmm6           /* (rate*cfl) ? (maxrate*cfl) */
        jbe     1f
        movapd  %xmm2, %xmm9            /* maxrate = rate */
        movapd  %xmm6, %xmm10           /* maxrate*cfl = rate*cfl */
1:
        /* ---------------- cell 1 (base + 56) ---------------- */
        movsd   64(%rsi), %xmm3
        andpd   %xmm12, %xmm3
        movsd   96(%rsi), %xmm7
        mulsd   88(%rsi), %xmm7
        divsd   56(%rsi), %xmm7
        sqrtsd  %xmm7, %xmm7
        addsd   %xmm7, %xmm3
        mulsd   %xmm8, %xmm3
        movapd  %xmm3, %xmm7
        mulsd   %xmm1, %xmm7
        ucomisd %xmm10, %xmm7
        jbe     1f
        movapd  %xmm3, %xmm9
        movapd  %xmm7, %xmm10
1:
        /* ---------------- cell 2 (base + 112) --------------- */
        movsd   120(%rsi), %xmm4
        andpd   %xmm12, %xmm4
        movsd   152(%rsi), %xmm13
        mulsd   144(%rsi), %xmm13
        divsd   112(%rsi), %xmm13
        sqrtsd  %xmm13, %xmm13
        addsd   %xmm13, %xmm4
        mulsd   %xmm8, %xmm4
        movapd  %xmm4, %xmm13
        mulsd   %xmm1, %xmm13
        ucomisd %xmm10, %xmm13
        jbe     1f
        movapd  %xmm4, %xmm9
        movapd  %xmm13, %xmm10
1:
        /* ---------------- cell 3 (base + 168) --------------- */
        movsd   176(%rsi), %xmm5
        andpd   %xmm12, %xmm5
        movsd   208(%rsi), %xmm14
        mulsd   200(%rsi), %xmm14
        divsd   168(%rsi), %xmm14
        sqrtsd  %xmm14, %xmm14
        addsd   %xmm14, %xmm5
        mulsd   %xmm8, %xmm5
        movapd  %xmm5, %xmm14
        mulsd   %xmm1, %xmm14
        ucomisd %xmm10, %xmm14
        jbe     1f
        movapd  %xmm5, %xmm9
        movapd  %xmm14, %xmm10
1:
        add     $224, %rsi              /* 4 cells * 7 doubles * 8 bytes  */
        dec     %rax
        jnz     .Lloop4

        /* ------------- remainder: 0 .. 3 cells -------------- */
.Ltail:
        test    %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Ltail_loop:
        movsd   8(%rsi), %xmm2
        andpd   %xmm12, %xmm2           /* u = |vx| */
        movsd   40(%rsi), %xmm6         /* gamma */
        mulsd   32(%rsi), %xmm6         /* gamma * pres */
        divsd   0(%rsi), %xmm6          /* (gamma*pres) / dens */
        sqrtsd  %xmm6, %xmm6            /* sqrt(...) */
        addsd   %xmm6, %xmm2            /* u + sqrt(...) */
        mulsd   %xmm8, %xmm2            /* rate */
        movapd  %xmm2, %xmm6
        mulsd   %xmm1, %xmm6            /* rate * cfl */
        ucomisd %xmm10, %xmm6
        jbe     1f
        movapd  %xmm2, %xmm9            /* maxrate = rate */
        movapd  %xmm6, %xmm10           /* maxrate*cfl = rate*cfl */
1:
        add     $56, %rsi               /* one cell = 7 doubles */
        dec     %rdi
        jnz     .Ltail_loop

        /* ------------------- return value ------------------- */
.Ldone:
        ucomisd %xmm11, %xmm9           /* maxrate ? 0.0 */
        jne     1f                      /* non-zero -> cfl / maxrate */
        movsd   .LC_max(%rip), %xmm0    /* DBL_MAX */
        ret
1:
        movapd  %xmm1, %xmm0            /* cfl */
        divsd   %xmm9, %xmm0            /* cfl / maxrate */
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .p2align 3
.LC_one:
        .double 1.0
.LC_abs:
        .quad   0x7fffffffffffffff      /* clears the sign bit */
.LC_max:
        .quad   0x7fefffffffffffff      /* DBL_MAX */

        .section .note.GNU-stack,"",@progbits
