/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64 ABI:   rdi = n , rsi = q , xmm0 = tiny , rdx = shock
 *
 * Cell layout (7 doubles, 56 bytes per cell).  Cell i occupies the doubles
 * q[7*(i+1) .. 7*(i+1)+6], i.e. byte offsets from the cell base:
 *      +0  DENS   +8  VELX   +16 VELY   +24 VELZ
 *     +32  PRES   +40 GAMC   +48 RHOE
 *
 * Use per cell C(i):
 *      sound(C) = sqrt( GAMC * PRES / (DENS > tiny ? DENS : tiny) )
 *      minp = min( PRES(i-1), PRES(i), PRES(i+1) )
 *      minc = min( sound(i-1), sound(i), sound(i+1) )
 *      divv  = 0.5 * (VELX(i+1) - VELX(i-1))
 *      gradp = fabs( 0.5 * (PRES(i+1) - PRES(i-1)) )
 *      shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)  ?  1 : 0
 *
 * Loop invariant at .Lloop (iteration i):
 *      rsi = base of cell (i-1) = q + 56*i
 *      rdx = &shock[i]
 *      rcx = n - i
 *
 * vminsd/vmaxsd are used with SRC1 = current accumulator, SRC2 = the new
 * element, which reproduces exactly the C conditionals
 *      minp = minp < p ? minp : p        (vminsd)
 *      r    = r > tiny ? r : tiny        (vmaxsd)
 * including their NaN behaviour.
 */

        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        vmovsd          .LD_MAX(%rip), %xmm11           /* DBL_MAX            */
        vmovsd          .LD_HALF(%rip), %xmm13          /* 0.5                */
        vmovsd          .LD_TENTH(%rip), %xmm12         /* 0.1                */
        vmovapd         %xmm0, %xmm15                   /* tiny               */

        movq            %rdi, %rcx                      /* rcx = n            */
        testq           %rcx, %rcx
        jle             .Ldone

        .p2align 4
.Lloop:
        vmovapd         %xmm11, %xmm0                   /* minp = DBL_MAX     */
        vmovapd         %xmm11, %xmm1                   /* minc = DBL_MAX     */

/* -------------------------- cell i-1 : base 0(%rsi) ---------------------- */
        vmovsd          0(%rsi), %xmm4                  /* DENS(i-1)          */
        vmovsd          32(%rsi), %xmm2                 /* PRES(i-1)          */
        vmovsd          40(%rsi), %xmm3                 /* GAMC(i-1)          */
        vminsd          %xmm2, %xmm0, %xmm0             /* minp = min(minp,p) */
        vmulsd          %xmm3, %xmm2, %xmm3             /* gamma * p          */
        vmaxsd          %xmm15, %xmm4, %xmm4            /* r = r>tiny ? r : tiny */
        vdivsd          %xmm4, %xmm3, %xmm3             /* (gamma*p)/r        */
        vsqrtsd         %xmm3, %xmm3, %xmm3             /* sound(i-1)         */
        vminsd          %xmm3, %xmm1, %xmm1             /* minc = min(minc,c) */

/* -------------------------- cell i   : base 56(%rsi) --------------------- */
        vmovsd          56(%rsi), %xmm4                 /* DENS(i)            */
        vmovsd          88(%rsi), %xmm2                 /* PRES(i)            */
        vmovsd          96(%rsi), %xmm3                 /* GAMC(i)            */
        vminsd          %xmm2, %xmm0, %xmm0             /* minp = min(minp,p) */
        vmulsd          %xmm3, %xmm2, %xmm3             /* gamma * p          */
        vmaxsd          %xmm15, %xmm4, %xmm4            /* r = r>tiny ? r : tiny */
        vdivsd          %xmm4, %xmm3, %xmm3             /* (gamma*p)/r        */
        vsqrtsd         %xmm3, %xmm3, %xmm3             /* sound(i)           */
        vminsd          %xmm3, %xmm1, %xmm1             /* minc = min(minc,c) */

/* -------------------------- cell i+1 : base 112(%rsi) -------------------- */
        vmovsd          112(%rsi), %xmm4                /* DENS(i+1)          */
        vmovsd          144(%rsi), %xmm2                /* PRES(i+1)          */
        vmovsd          152(%rsi), %xmm3                /* GAMC(i+1)          */
        vminsd          %xmm2, %xmm0, %xmm0             /* minp = min(minp,p) */
        vmulsd          %xmm3, %xmm2, %xmm3             /* gamma * p          */
        vmaxsd          %xmm15, %xmm4, %xmm4            /* r = r>tiny ? r : tiny */
        vdivsd          %xmm4, %xmm3, %xmm3             /* (gamma*p)/r        */
        vsqrtsd         %xmm3, %xmm3, %xmm3             /* sound(i+1)         */
        vminsd          %xmm3, %xmm1, %xmm1             /* minc = min(minc,c) */

/* -------------------------- divv and gradp ------------------------------- */
        vmovsd          8(%rsi), %xmm2                  /* VELX(i-1)          */
        vmovsd          120(%rsi), %xmm3                /* VELX(i+1)          */
        vsubsd          %xmm2, %xmm3, %xmm3             /* vx(i+1) - vx(i-1)  */
        vmulsd          %xmm13, %xmm3, %xmm3            /* divv = 0.5 * (...) */

        vmovsd          32(%rsi), %xmm2                 /* PRES(i-1)          */
        vmovsd          144(%rsi), %xmm4                /* PRES(i+1)          */
        vsubsd          %xmm2, %xmm4, %xmm4             /* p(i+1) - p(i-1)    */
        vmulsd          %xmm13, %xmm4, %xmm4            /* 0.5 * dp           */
        vandpd          .LD_ABS(%rip), %xmm4, %xmm4     /* gradp = |gradp|    */

/* -------------------------- the two tests -------------------------------- */
        xorl            %eax, %eax                      /* result = 0         */

        vmulsd          %xmm13, %xmm0, %xmm5            /* 0.5 * minp         */
        vucomisd        %xmm5, %xmm4                    /* gradp ? 0.5*minp   */
        jb              .Lstore                         /* gradp < ... -> 0   */

        vmulsd          %xmm12, %xmm1, %xmm5            /* 0.1 * minc         */
        vxorpd          .LD_NEG(%rip), %xmm5, %xmm5     /* -(0.1*minc)        */
        vucomisd        %xmm3, %xmm5                    /* -(0.1*minc) ? divv */
        jb              .Lstore
        movl            $1, %eax
.Lstore:
        movq            %rax, (%rdx)                    /* shock[i] = 0 or 1  */

/* -------------------------- next cell ------------------------------------ */
        addq            $56, %rsi                       /* next cell(i-1) base */
        addq            $8, %rdx                        /* next shock[i]       */
        decq            %rcx
        jnz             .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

/* ------------------------- floating point constants ---------------------- */
        .section        .rodata
        .align 16
.LD_MAX:                                        /* DBL_MAX                    */
        .quad   0x7FEFFFFFFFFFFFFF

        .align 16
.LD_HALF:                                       /* 0.5                        */
        .quad   0x3FE0000000000000

        .align 16
.LD_TENTH:                                      /* 0.1                        */
        .quad   0x3FB999999999999A

        .align 16
.LD_ABS:                                        /* clear sign bit             */
        .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

        .align 16
.LD_NEG:                                        /* flip sign bit              */
        .quad   0x8000000000000000, 0x8000000000000000

        .section        .note.GNU-stack,"",@progbits
