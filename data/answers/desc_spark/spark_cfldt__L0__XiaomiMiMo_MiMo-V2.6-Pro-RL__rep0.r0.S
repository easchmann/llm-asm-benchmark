/*
 *  double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 *  System V AMD64 ABI:
 *      rdi  = n
 *      rsi  = q
 *      xmm0 = dx
 *      xmm1 = cfl
 *      xmm0 = returned value
 *
 *  Cell layout: 7 doubles per cell
 *      0:DENS 1:VELX 2:VELY 3:VELZ 4:PRES 5:GAMC 6:RHOE
 *
 *  Only caller-saved registers are used, no stack frame is created.
 *  The loop keeps both "maxrate" and "fl(maxrate*cfl)"; the latter is
 *  exactly the value the reference C code recomputes on every test, so
 *  the branching behaviour (including rounding/ties) is bit-for-bit the
 *  same as the source loop.
 */

        .text
        .p2align 4
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        movsd   .Lconst_one(%rip), %xmm7    /* xmm7 = 1.0                  */
        divsd   %xmm0, %xmm7                /* xmm7 = inv = 1.0 / dx       */
        movsd   %xmm1, %xmm5                /* xmm5 = cfl                  */
        xorpd   %xmm6, %xmm6                /* xmm6 = maxrate = 0.0        */
        xorpd   %xmm2, %xmm2                /* xmm2 = fl(maxrate*cfl)=0.0  */

        testq   %rdi, %rdi
        jle     .Lresult
        movq    %rdi, %rcx                  /* rcx = cells still to do     */

        .p2align 4
/*
 *  Main loop: two cells per iteration.  All arithmetic of one cell is
 *  completely independent of the other cell, the max-update tests are
 *  however issued in cell order so the result is identical to the C loop.
 */
.Lloop2:
        cmpq    $2, %rcx
        jb      .Ltail

        movsd   (%rsi), %xmm8               /* d0                          */
        movsd   8(%rsi), %xmm9              /* vx0                         */
        movsd   32(%rsi), %xmm10            /* p0                          */
        movsd   40(%rsi), %xmm11            /* g0                          */
        movsd   56(%rsi), %xmm12            /* d1                          */
        movsd   64(%rsi), %xmm13            /* vx1                         */
        movsd   88(%rsi), %xmm14            /* p1                          */
        movsd   96(%rsi), %xmm15            /* g1                          */
        addq    $112, %rsi

        andpd   .Labsl(%rip), %xmm9         /* u0 = |vx0|                  */
        andpd   .Labsl(%rip), %xmm13        /* u1 = |vx1|                  */

        mulsd   %xmm10, %xmm11              /* g0*p0                       */
        divsd   %xmm8, %xmm11               /* g0*p0/d0                    */
        sqrtsd  %xmm11, %xmm11              /* cs0                         */
        addsd   %xmm9, %xmm11               /* cs0 + u0                    */
        mulsd   %xmm7, %xmm11               /* rate0 = (...)*inv           */

        mulsd   %xmm14, %xmm15              /* g1*p1                       */
        divsd   %xmm12, %xmm15              /* g1*p1/d1                    */
        sqrtsd  %xmm15, %xmm15              /* cs1                         */
        addsd   %xmm13, %xmm15              /* cs1 + u1                    */
        mulsd   %xmm7, %xmm15               /* rate1 = (...)*inv           */

        /* update with cell 0 */
        movapd  %xmm11, %xmm8
        mulsd   %xmm5, %xmm8                /* rate0 * cfl                 */
        ucomisd %xmm2, %xmm8
        jbe     .Ltwo_b
        movapd  %xmm11, %xmm6               /* maxrate = rate0             */
        movapd  %xmm8, %xmm2                /* cached rate0*cfl            */
.Ltwo_b:
        /* update with cell 1 */
        movapd  %xmm15, %xmm9
        mulsd   %xmm5, %xmm9                /* rate1 * cfl                 */
        ucomisd %xmm2, %xmm9
        jbe     .Ltwo_next
        movapd  %xmm15, %xmm6               /* maxrate = rate1             */
        movapd  %xmm9, %xmm2                /* cached rate1*cfl            */
.Ltwo_next:
        subq    $2, %rcx
        jmp     .Lloop2

        .p2align 4
/*
 *  Tail: 0 or 1 cells (0 only possible for n == 0, handled above)
 */
.Ltail:
        testq   %rcx, %rcx
        jz      .Lresult

.Lloop1:
        movsd   (%rsi), %xmm8               /* d                           */
        movsd   8(%rsi), %xmm9              /* vx                          */
        movsd   32(%rsi), %xmm10            /* p                           */
        movsd   40(%rsi), %xmm11            /* g                           */
        addq    $56, %rsi

        andpd   .Labsl(%rip), %xmm9         /* u = |vx|                    */
        mulsd   %xmm10, %xmm11              /* g*p                         */
        divsd   %xmm8, %xmm11               /* g*p/d                       */
        sqrtsd  %xmm11, %xmm11              /* cs                          */
        addsd   %xmm9, %xmm11               /* cs + u                      */
        mulsd   %xmm7, %xmm11               /* rate = (...)*inv            */

        movapd  %xmm11, %xmm8
        mulsd   %xmm5, %xmm8                /* rate * cfl                  */
        ucomisd %xmm2, %xmm8
        jbe     .Lone_next
        movapd  %xmm11, %xmm6               /* maxrate = rate              */
        movapd  %xmm8, %xmm2                /* cached rate*cfl             */
.Lone_next:
        decq    %rcx
        jnz     .Lloop1

/*
 *  return maxrate != 0.0 ? cfl / maxrate : DBL_MAX;
 */
.Lresult:
        pxor    %xmm3, %xmm3                /* 0.0                         */
        ucomisd %xmm3, %xmm6                /* compare maxrate with 0.0    */
        jp      .Ldivide                    /* NaN: "!= 0" is true         */
        je      .Lmaxval                    /* maxrate == 0.0              */
.Ldivide:
        movsd   %xmm5, %xmm0                /* cfl                         */
        divsd   %xmm6, %xmm0                /* cfl / maxrate               */
        ret
.Lmaxval:
        movabs  $0x7FEFFFFFFFFFFFFF, %rax   /* DBL_MAX = 1.7976931348623157e308 */
        movq    %rax, %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .balign 16
.Labsl:                                 /* sign-bit clear masks            */
        .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
        .balign 8
.Lconst_one:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
