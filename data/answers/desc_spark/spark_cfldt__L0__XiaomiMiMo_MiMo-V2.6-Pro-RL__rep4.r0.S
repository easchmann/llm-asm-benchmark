/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 *   %rdi = n   %rsi = q   %xmm0 = dx   %xmm1 = cfl
 *
 * Cell i occupies q[7*i .. 7*i+6] with
 *   DENS=0 (off  0), VELX=1 (off  8), VELY=2 (off 16), VELZ=3 (off 24),
 *   PRES=4 (off 32), GAMC=5 (off 40), RHOE=6 (off 48)   -> 56 bytes/cell
 *
 * The loop keeps both `maxrate` and its product with cfl, so the
 * comparison is literally fl(rate*cfl) > fl(maxrate*cfl), exactly as in
 * the reference C code.
 */

        .file   "spark_cfldt.S"
        .text
        .p2align 4,,15
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        movsd   .LC1(%rip), %xmm7
        divsd   %xmm0, %xmm7            /* xmm7 = inv = 1.0 / dx          */
        movapd  .LC2(%rip), %xmm4       /* mask clearing the sign bit     */
        xorpd   %xmm2, %xmm2            /* maxrate     = 0.0              */
        xorpd   %xmm3, %xmm3            /* maxrate_cfl = 0.0 * cfl = 0.0  */

        testq   %rdi, %rdi
        jle     .Ldone                  /* n <= 0 -> returns DBL_MAX      */
        cmpq    $4, %rdi
        jb      .Ltail

        .p2align 4
.Lloop4:
        /* ---- cell 0 (offset 0) ---- */
        movsd   32(%rsi), %xmm8
        mulsd   40(%rsi), %xmm8         /* gamc * pres                    */
        divsd   0(%rsi), %xmm8          /* gamc * pres / dens             */
        movsd   8(%rsi), %xmm9          /* velx                           */
        andpd   %xmm4, %xmm9            /* u = |velx|                     */
        sqrtsd  %xmm8, %xmm8
        addsd   %xmm8, %xmm9            /* u + sqrt(...)                  */
        mulsd   %xmm7, %xmm9            /* rate = (...) * inv             */
        movapd  %xmm9, %xmm8
        mulsd   %xmm1, %xmm8            /* rate * cfl                     */
        comisd  %xmm3, %xmm8            /* rate*cfl > maxrate*cfl ?       */
        jbe     1f
        movapd  %xmm9, %xmm2
        movapd  %xmm8, %xmm3
1:

        /* ---- cell 1 (offset 56) ---- */
        movsd   88(%rsi), %xmm10
        mulsd   96(%rsi), %xmm10
        divsd   56(%rsi), %xmm10
        movsd   64(%rsi), %xmm11
        andpd   %xmm4, %xmm11
        sqrtsd  %xmm10, %xmm10
        addsd   %xmm10, %xmm11
        mulsd   %xmm7, %xmm11
        movapd  %xmm11, %xmm10
        mulsd   %xmm1, %xmm10
        comisd  %xmm3, %xmm10
        jbe     1f
        movapd  %xmm11, %xmm2
        movapd  %xmm10, %xmm3
1:

        /* ---- cell 2 (offset 112) ---- */
        movsd   144(%rsi), %xmm12
        mulsd   152(%rsi), %xmm12
        divsd   112(%rsi), %xmm12
        movsd   120(%rsi), %xmm13
        andpd   %xmm4, %xmm13
        sqrtsd  %xmm12, %xmm12
        addsd   %xmm12, %xmm13
        mulsd   %xmm7, %xmm13
        movapd  %xmm13, %xmm12
        mulsd   %xmm1, %xmm12
        comisd  %xmm3, %xmm12
        jbe     1f
        movapd  %xmm13, %xmm2
        movapd  %xmm12, %xmm3
1:

        /* ---- cell 3 (offset 168) ---- */
        movsd   200(%rsi), %xmm14
        mulsd   208(%rsi), %xmm14
        divsd   168(%rsi), %xmm14
        movsd   176(%rsi), %xmm15
        andpd   %xmm4, %xmm15
        sqrtsd  %xmm14, %xmm14
        addsd   %xmm14, %xmm15
        mulsd   %xmm7, %xmm15
        movapd  %xmm15, %xmm14
        mulsd   %xmm1, %xmm14
        comisd  %xmm3, %xmm14
        jbe     1f
        movapd  %xmm15, %xmm2
        movapd  %xmm14, %xmm3
1:

        addq    $224, %rsi              /* 4 cells                        */
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lloop4
        testq   %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Ltail:
        /* ---- one remaining cell ---- */
        movsd   32(%rsi), %xmm8
        mulsd   40(%rsi), %xmm8
        divsd   0(%rsi), %xmm8
        movsd   8(%rsi), %xmm9
        andpd   %xmm4, %xmm9
        sqrtsd  %xmm8, %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm7, %xmm9
        movapd  %xmm9, %xmm8
        mulsd   %xmm1, %xmm8
        comisd  %xmm3, %xmm8
        jbe     1f
        movapd  %xmm9, %xmm2
        movapd  %xmm8, %xmm3
1:
        addq    $56, %rsi
        decq    %rdi
        jnz     .Ltail

.Ldone:
        xorpd   %xmm5, %xmm5            /* 0.0                            */
        comisd  %xmm5, %xmm2            /* maxrate != 0.0 ?               */
        jp      .Lratio                 /* unordered -> treated as != 0   */
        je      .Lmax                   /* maxrate == 0.0 (or -0.0)       */
.Lratio:
        movapd  %xmm1, %xmm0
        divsd   %xmm2, %xmm0            /* cfl / maxrate                  */
        ret
.Lmax:
        movsd   .LC3(%rip), %xmm0       /* DBL_MAX                        */
        ret
        .size   spark_cfldt, .-spark_cfldt

        .section        .rodata
        .align  16
.LC2:
        .quad   0x7fffffffffffffff
        .quad   0x0000000000000000
.LC1:
        .quad   0x3ff0000000000000              /* 1.0    */
.LC3:
        .quad   0x7fefffffffffffff              /* DBL_MAX */

        .section        .note.GNU-stack,"",@progbits
