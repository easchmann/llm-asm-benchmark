/*
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux);
 *
 *  x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax), SSE2 only.
 *  The flattening, WENO5 reconstruction, Riemann solver and artificial
 *  viscosity term are all inlined into one loop; no other function is
 *  called.
 */

        .section        .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .align  8
.Lc0:   .double 0.0
.Lc1:   .double 1.0
.Lc2:   .double 2.0
.Lc3:   .double 3.0
.Lc4:   .double 4.0
.Lc5:   .double 5.0
.Lc6:   .double 6.0
.Lc7:   .double 7.0
.Lc11:  .double 11.0
.Lc12:  .double 12.0
.Lc13:  .double 13.0
.Lq10:  .double 0.1
.Lq25:  .double 0.25
.Lq30:  .double 0.3
.Lq50:  .double 0.5
.Lq60:  .double 0.6
.Lq75:  .double 0.75
.Lq85:  .double 0.85
.Le99:  .double 1.0e-99
.Le36:  .double 1.0e-36

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x280, %rsp

        /*
         *  r15 = n, r12 = &Q(0,0), r13 = shock, r14 = flux, rbx = c
         *
         *  0x000 tiny  0x008 smalldens  0x010 smallpres  0x018 cvisc
         *  0x020 (0.85-0.75)  0x028 2/6  0x030 -7/6  0x038 11/6
         *  0x040 -1/6          0x048 5/6  0x050 13/12
         *  0x058 hybrid       0x060 f
         *  0x070 prevp[7]     0x0B0 qm[7]     0x0F0 qp[7]
         *  0x130 UL[5]  0x158 UR[5]  0x180 FL[5]  0x1A8 FR[5]  0x1D0 US[5]
         *  0x1F8 b1  0x200 b2  0x208 b3  0x210 tau
         *  0x218 SL  0x220 SR  0x228 qs  0x230 ps
         *  0x238 nL  0x240 nR  0x248 dL  0x250 dR
         */
        movq    %rdi, %r15
        leaq    224(%rsi), %r12
        movq    %rdx, %r13
        movq    %rcx, 0x058(%rsp)
        movq    %r8, %r14

        movsd   %xmm0, 0x000(%rsp)
        movsd   %xmm1, 0x008(%rsp)
        movsd   %xmm2, 0x010(%rsp)
        movsd   %xmm3, 0x018(%rsp)

        movsd   .Lq85(%rip), %xmm0
        subsd   .Lq75(%rip), %xmm0
        movsd   %xmm0, 0x020(%rsp)

        movsd   .Lc2(%rip), %xmm0
        divsd   .Lc6(%rip), %xmm0
        movsd   %xmm0, 0x028(%rsp)

        movsd   .Lc7(%rip), %xmm0
        divsd   .Lc6(%rip), %xmm0
        movsd   .Lc0(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, 0x030(%rsp)

        movsd   .Lc11(%rip), %xmm0
        divsd   .Lc6(%rip), %xmm0
        movsd   %xmm0, 0x038(%rsp)

        movsd   .Lc1(%rip), %xmm0
        divsd   .Lc6(%rip), %xmm0
        movsd   .Lc0(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, 0x040(%rsp)

        movsd   .Lc5(%rip), %xmm0
        divsd   .Lc6(%rip), %xmm0
        movsd   %xmm0, 0x048(%rsp)

        movsd   .Lc13(%rip), %xmm0
        divsd   .Lc12(%rip), %xmm0
        movsd   %xmm0, 0x050(%rsp)

        movq    $-1, %rbx

        .p2align 4
.Lloop:
        imulq   $56, %rbx, %rax
        addq    %r12, %rax                  /* rax = &Q(c,0) */

        /***************** flattening(q, c) -> xmm11 **************/
        movsd   .Lc1(%rip), %xmm11
        leaq    -56(%rax), %rdx             /* p = &Q(ii,0), ii = c-1 */
        movl    $3, %r8d

        .p2align 4
.Lflat:
        movsd   88(%rdx), %xmm0             /* Q(ii+1,PRES) */
        subsd   -24(%rdx), %xmm0            /* - Q(ii-1,PRES) */
        andpd   .Labsmask(%rip), %xmm0      /* ad */

        movsd   144(%rdx), %xmm1            /* Q(ii+2,PRES) */
        subsd   -80(%rdx), %xmm1            /* - Q(ii-2,PRES) */
        andpd   .Labsmask(%rip), %xmm1      /* ad2 */

        movsd   .Le99(%rip), %xmm2
        movaps  %xmm2, %xmm3
        maxsd   %xmm1, %xmm3                /* max(ad2,1e-99) */
        movaps  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                /* beta */

        movsd   40(%rdx), %xmm5             /* Q(ii,GAMC) */
        mulsd   32(%rdx), %xmm5             /* * Q(ii,PRES) */
        divsd   %xmm5, %xmm0                /* z */

        movsd   .Lq85(%rip), %xmm6
        subsd   %xmm4, %xmm6                /* 0.85 - beta */
        divsd   0x020(%rsp), %xmm6
        maxsd   .Lc0(%rip), %xmm6
        minsd   .Lc1(%rip), %xmm6           /* f in [0,1] */

        movsd   64(%rdx), %xmm7             /* Q(ii+1,VELX) */
        movsd   -48(%rdx), %xmm8            /* Q(ii-1,VELX) */
        comisd  %xmm8, %xmm7
        jae     .Lflat_div                  /* not converging */

        movsd   .Lq75(%rip), %xmm9
        subsd   %xmm0, %xmm9                /* 0.75 - z */
        divsd   .Lq50(%rip), %xmm9
        maxsd   .Lc0(%rip), %xmm9
        minsd   .Lc1(%rip), %xmm9           /* fz */
        maxsd   %xmm9, %xmm6
        jmp     .Lflat_nx
.Lflat_div:
        movsd   .Lc1(%rip), %xmm6           /* f = 1 */
.Lflat_nx:
        minsd   %xmm6, %xmm11
        addq    $56, %rdx
        decl    %r8d
        jne     .Lflat

        movsd   %xmm11, 0x060(%rsp)         /* f */

        /***************** reconstruct ******************************/
        leaq    0x0B0(%rsp), %r8            /* &qm[0] */
        leaq    0x0F0(%rsp), %r9            /* &qp[0] */
        xorl    %r10d, %r10d                /* v */

        .p2align 4
.Lrec:
        movsd   -112(%rax,%r10,8), %xmm0    /* s0 */
        movsd   -56(%rax,%r10,8), %xmm1     /* s1 */
        movsd   (%rax,%r10,8), %xmm2        /* s2 */
        movsd   56(%rax,%r10,8), %xmm3      /* s3 */
        movsd   112(%rax,%r10,8), %xmm4     /* s4 */

        /* b1 */
        movaps  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6

        movaps  %xmm1, %xmm5
        mulsd   .Lc4(%rip), %xmm5
        movaps  %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movaps  %xmm2, %xmm5
        mulsd   .Lc3(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7

        mulsd   0x050(%rsp), %xmm6
        mulsd   .Lq25(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 0x1F8(%rsp)

        /* b2 */
        movaps  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6

        movaps  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7

        mulsd   0x050(%rsp), %xmm6
        mulsd   .Lq25(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 0x200(%rsp)

        /* b3 */
        movaps  %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movaps  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6

        movaps  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5
        movaps  %xmm3, %xmm7
        mulsd   .Lc4(%rip), %xmm7
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5

        mulsd   0x050(%rsp), %xmm6
        mulsd   .Lq25(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 0x208(%rsp)

        /* tau = |b1-b3| */
        movsd   0x1F8(%rsp), %xmm5
        subsd   %xmm6, %xmm5
        andpd   .Labsmask(%rip), %xmm5
        movsd   %xmm5, 0x210(%rsp)

        /* wi = 1 + tau / (bi + 1e-36) */
        movsd   0x1F8(%rsp), %xmm6
        addsd   .Le36(%rip), %xmm6
        divsd   %xmm6, %xmm5
        addsd   .Lc1(%rip), %xmm5
        movsd   %xmm5, 0x1F8(%rsp)

        movsd   0x210(%rsp), %xmm5
        movsd   0x200(%rsp), %xmm6
        addsd   .Le36(%rip), %xmm6
        divsd   %xmm6, %xmm5
        addsd   .Lc1(%rip), %xmm5
        movsd   %xmm5, 0x200(%rsp)

        movsd   0x210(%rsp), %xmm5
        movsd   0x208(%rsp), %xmm6
        addsd   .Le36(%rip), %xmm6
        divsd   %xmm6, %xmm5
        addsd   .Lc1(%rip), %xmm5
        movsd   %xmm5, 0x208(%rsp)

        /* ------------------ up ------------------ */
        movsd   0x1F8(%rsp), %xmm5
        mulsd   .Lq10(%rip), %xmm5
        movsd   0x200(%rsp), %xmm6
        mulsd   .Lq60(%rip), %xmm6
        movsd   0x208(%rsp), %xmm7
        mulsd   .Lq30(%rip), %xmm7

        movaps  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        movsd   .Lc1(%rip), %xmm9
        divsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm5
        mulsd   %xmm9, %xmm6
        mulsd   %xmm9, %xmm7

        movsd   0x028(%rsp), %xmm8
        mulsd   %xmm0, %xmm8
        movsd   0x030(%rsp), %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm9, %xmm8
        movsd   0x038(%rsp), %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm5, %xmm8

        movsd   0x040(%rsp), %xmm9
        mulsd   %xmm1, %xmm9
        movsd   0x048(%rsp), %xmm10
        mulsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm9
        movsd   0x028(%rsp), %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm8

        movsd   0x028(%rsp), %xmm9
        mulsd   %xmm2, %xmm9
        movsd   0x048(%rsp), %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9
        movsd   0x040(%rsp), %xmm10
        mulsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm8

        movsd   0x060(%rsp), %xmm9
        movaps  %xmm8, %xmm10
        mulsd   %xmm9, %xmm10
        movsd   .Lc1(%rip), %xmm11
        subsd   %xmm9, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        movsd   %xmm10, (%r9,%r10,8)

        /* ------------------ um ------------------ */
        movsd   0x1F8(%rsp), %xmm5
        mulsd   .Lq30(%rip), %xmm5
        movsd   0x200(%rsp), %xmm6
        mulsd   .Lq60(%rip), %xmm6
        movsd   0x208(%rsp), %xmm7
        mulsd   .Lq10(%rip), %xmm7

        movaps  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        movsd   .Lc1(%rip), %xmm9
        divsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm5
        mulsd   %xmm9, %xmm6
        mulsd   %xmm9, %xmm7

        movsd   0x040(%rsp), %xmm8
        mulsd   %xmm0, %xmm8
        movsd   0x048(%rsp), %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm9, %xmm8
        movsd   0x028(%rsp), %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm5, %xmm8

        movsd   0x028(%rsp), %xmm9
        mulsd   %xmm1, %xmm9
        movsd   0x048(%rsp), %xmm10
        mulsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm9
        movsd   0x040(%rsp), %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm8

        movsd   0x038(%rsp), %xmm9
        mulsd   %xmm2, %xmm9
        movsd   0x030(%rsp), %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9
        movsd   0x028(%rsp), %xmm10
        mulsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm8

        movsd   0x060(%rsp), %xmm9
        movaps  %xmm8, %xmm12
        mulsd   %xmm9, %xmm12
        movsd   .Lc1(%rip), %xmm11
        subsd   %xmm9, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm12

        /* if ((up-s2)*(s2-um) <= 0) up = um = s2 */
        movsd   (%r9,%r10,8), %xmm10
        movaps  %xmm10, %xmm13
        subsd   %xmm2, %xmm13
        movaps  %xmm2, %xmm14
        subsd   %xmm12, %xmm14
        mulsd   %xmm14, %xmm13
        xorpd   %xmm15, %xmm15
        comisd  %xmm15, %xmm13
        ja      .Lrec_keep
        movaps  %xmm2, %xmm10
        movaps  %xmm2, %xmm12
.Lrec_keep:
        movsd   %xmm10, (%r9,%r10,8)
        movsd   %xmm12, (%r8,%r10,8)

        incq    %r10
        cmpq    $7, %r10
        jb      .Lrec

        /***************** clamps ***********************************/
        movsd   0x008(%rsp), %xmm0
        movsd   0x010(%rsp), %xmm1

        movsd   (%r9), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%r9)
        movsd   32(%r9), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%r9)

        movsd   (%r8), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%r8)
        movsd   32(%r8), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%r8)

        /***************** face part *********************************/
        testq   %rbx, %rbx
        js      .Lnext

        leaq    (%rbx,%rbx,4), %rax
        leaq    (%r14,%rax,8), %r11         /* r11 = F */

        xorl    %r10d, %r10d                /* hll flag */
        cmpq    $0, 0x058(%rsp)
        je      .Lnoflag
        movq    (%r13,%rbx,8), %rax
        orq     8(%r13,%rbx,8), %rax
        setne   %r10b
.Lnoflag:

        /* --------- riemann(prevp, qm, hll, tiny, F) ------------- */
        movsd   0x070(%rsp), %xmm3          /* rL */
        movsd   0x078(%rsp), %xmm4          /* uL */
        movsd   0x090(%rsp), %xmm5          /* pL */
        movsd   0x0B0(%rsp), %xmm6          /* rR */
        movsd   0x0B8(%rsp), %xmm7          /* uR */
        movsd   0x0D0(%rsp), %xmm8          /* pR */
        movsd   0x000(%rsp), %xmm9          /* tiny */
        xorpd   %xmm10, %xmm10

        comisd  %xmm9, %xmm3
        jae     .Lg1
        comisd  %xmm10, %xmm3
        ja      .LzeroF
.Lg1:
        comisd  %xmm9, %xmm6
        jae     .Lg2
        comisd  %xmm10, %xmm6
        ja      .LzeroF
.Lg2:
        comisd  %xmm9, %xmm5
        jae     .Lg3
        comisd  %xmm10, %xmm5
        ja      .LzeroF
.Lg3:
        comisd  %xmm9, %xmm8
        jae     .Lg4
        comisd  %xmm10, %xmm8
        ja      .LzeroF
.Lg4:

        movsd   0x098(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        divsd   %xmm3, %xmm0
        sqrtsd  %xmm0, %xmm0                /* cL */
        movsd   0x0D8(%rsp), %xmm1
        mulsd   %xmm8, %xmm1
        divsd   %xmm6, %xmm1
        sqrtsd  %xmm1, %xmm1                /* cR */

        movaps  %xmm4, %xmm2
        subsd   %xmm0, %xmm2
        movaps  %xmm7, %xmm3
        subsd   %xmm1, %xmm3
        minsd   %xmm3, %xmm2                /* SL */
        movsd   %xmm2, 0x218(%rsp)

        movaps  %xmm4, %xmm2
        addsd   %xmm0, %xmm2
        movaps  %xmm7, %xmm3
        addsd   %xmm1, %xmm3
        maxsd   %xmm3, %xmm2                /* SR */
        movsd   %xmm2, 0x220(%rsp)

        /* UL */
        movsd   0x078(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   0x080(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   0x088(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0                /* u2L */

        movsd   0x070(%rsp), %xmm1
        movsd   %xmm1, 0x130(%rsp)
        movaps  %xmm1, %xmm2
        mulsd   0x078(%rsp), %xmm2
        movsd   %xmm2, 0x138(%rsp)
        movaps  %xmm1, %xmm2
        mulsd   0x080(%rsp), %xmm2
        movsd   %xmm2, 0x140(%rsp)
        movaps  %xmm1, %xmm2
        mulsd   0x088(%rsp), %xmm2
        movsd   %xmm2, 0x148(%rsp)
        movaps  %xmm1, %xmm2
        mulsd   .Lq50(%rip), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   0x0A0(%rsp), %xmm2
        movsd   %xmm2, 0x150(%rsp)

        /* UR */
        movsd   0x0B8(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   0x0C0(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   0x0C8(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0                /* u2R */

        movsd   0x0B0(%rsp), %xmm1
        movsd   %xmm1, 0x158(%rsp)
        movaps  %xmm1, %xmm2
        mulsd   0x0B8(%rsp), %xmm2
        movsd   %xmm2, 0x160(%rsp)
        movaps  %xmm1, %xmm2
        mulsd   0x0C0(%rsp), %xmm2
        movsd   %xmm2, 0x168(%rsp)
        movaps  %xmm1, %xmm2
        mulsd   0x0C8(%rsp), %xmm2
        movsd   %xmm2, 0x170(%rsp)
        movaps  %xmm1, %xmm2
        mulsd   .Lq50(%rip), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   0x0E0(%rsp), %xmm2
        movsd   %xmm2, 0x178(%rsp)

        /* FL */
        movsd   0x070(%rsp), %xmm0
        mulsd   0x078(%rsp), %xmm0
        movsd   %xmm0, 0x180(%rsp)
        movaps  %xmm0, %xmm1
        mulsd   0x078(%rsp), %xmm1
        addsd   0x090(%rsp), %xmm1
        movsd   %xmm1, 0x188(%rsp)
        movaps  %xmm0, %xmm1
        mulsd   0x080(%rsp), %xmm1
        movsd   %xmm1, 0x190(%rsp)
        movaps  %xmm0, %xmm1
        mulsd   0x088(%rsp), %xmm1
        movsd   %xmm1, 0x198(%rsp)
        movsd   0x150(%rsp), %xmm1
        addsd   0x090(%rsp), %xmm1
        mulsd   0x078(%rsp), %xmm1
        movsd   %xmm1, 0x1A0(%rsp)

        /* FR */
        movsd   0x0B0(%rsp), %xmm0
        mulsd   0x0B8(%rsp), %xmm0
        movsd   %xmm0, 0x1A8(%rsp)
        movaps  %xmm0, %xmm1
        mulsd   0x0B8(%rsp), %xmm1
        addsd   0x0D0(%rsp), %xmm1
        movsd   %xmm1, 0x1B0(%rsp)
        movaps  %xmm0, %xmm1
        mulsd   0x0C0(%rsp), %xmm1
        movsd   %xmm1, 0x1B8(%rsp)
        movaps  %xmm0, %xmm1
        mulsd   0x0C8(%rsp), %xmm1
        movsd   %xmm1, 0x1C0(%rsp)
        movsd   0x178(%rsp), %xmm1
        addsd   0x0D0(%rsp), %xmm1
        mulsd   0x0B8(%rsp), %xmm1
        movsd   %xmm1, 0x1C8(%rsp)

        testl   %r10d, %r10d
        jne     .Lhll

        /* ---------- Einfeldt (non-HLL) solver ---------- */
        xorpd   %xmm0, %xmm0
        movsd   0x218(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jae     .LcopyFL                    /* SL >= 0 */

        movsd   0x218(%rsp), %xmm0
        subsd   0x078(%rsp), %xmm0          /* nL */
        movsd   0x220(%rsp), %xmm1
        subsd   0x0B8(%rsp), %xmm1          /* nR */
        movsd   %xmm0, 0x238(%rsp)
        movsd   %xmm1, 0x240(%rsp)

        movsd   0x0B0(%rsp), %xmm2
        mulsd   0x0B8(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   0x070(%rsp), %xmm3
        mulsd   0x078(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        subsd   %xmm3, %xmm2
        addsd   0x090(%rsp), %xmm2
        subsd   0x0D0(%rsp), %xmm2          /* numerator */

        movsd   0x0B0(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   0x070(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        subsd   %xmm4, %xmm3                /* denominator */
        divsd   %xmm3, %xmm2                /* qs */
        movsd   %xmm2, 0x228(%rsp)

        movsd   0x218(%rsp), %xmm5
        subsd   %xmm2, %xmm5
        movsd   %xmm5, 0x248(%rsp)          /* dL */
        movsd   0x220(%rsp), %xmm5
        subsd   %xmm2, %xmm5
        movsd   %xmm5, 0x250(%rsp)          /* dR */

        movsd   0x070(%rsp), %xmm7
        mulsd   %xmm0, %xmm7
        movaps  %xmm2, %xmm8
        subsd   0x078(%rsp), %xmm8
        mulsd   %xmm8, %xmm7
        addsd   0x090(%rsp), %xmm7          /* ps */
        movsd   %xmm7, 0x230(%rsp)

        xorpd   %xmm9, %xmm9
        comisd  %xmm9, %xmm2
        jae     .Lqspos
        movsd   0x220(%rsp), %xmm3
        comisd  %xmm9, %xmm3
        jae     .Lqsmid
        jmp     .LcopyFR

        /* qs >= 0 : star state between SL and the contact */
.Lqspos:
        movsd   0x130(%rsp), %xmm3
        mulsd   0x238(%rsp), %xmm3
        divsd   0x248(%rsp), %xmm3
        movsd   %xmm3, 0x1D0(%rsp)
        mulsd   0x228(%rsp), %xmm3
        movsd   %xmm3, 0x1D8(%rsp)
        movsd   0x140(%rsp), %xmm3
        mulsd   0x238(%rsp), %xmm3
        divsd   0x248(%rsp), %xmm3
        movsd   %xmm3, 0x1E0(%rsp)
        movsd   0x148(%rsp), %xmm3
        mulsd   0x238(%rsp), %xmm3
        divsd   0x248(%rsp), %xmm3
        movsd   %xmm3, 0x1E8(%rsp)
        movsd   0x150(%rsp), %xmm3
        mulsd   0x238(%rsp), %xmm3
        divsd   0x248(%rsp), %xmm3
        movsd   0x230(%rsp), %xmm4
        mulsd   0x228(%rsp), %xmm4
        movsd   0x090(%rsp), %xmm5
        mulsd   0x078(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        divsd   0x248(%rsp), %xmm4
        addsd   %xmm4, %xmm3
        movsd   %xmm3, 0x1F0(%rsp)
        leaq    0x130(%rsp), %rsi
        leaq    0x180(%rsp), %rdi
        movsd   0x218(%rsp), %xmm0
        jmp     .Lusfin

        /* qs < 0 but SR >= 0 */
.Lqsmid:
        movsd   0x158(%rsp), %xmm3
        mulsd   0x240(%rsp), %xmm3
        divsd   0x250(%rsp), %xmm3
        movsd   %xmm3, 0x1D0(%rsp)
        mulsd   0x228(%rsp), %xmm3
        movsd   %xmm3, 0x1D8(%rsp)
        movsd   0x168(%rsp), %xmm3
        mulsd   0x240(%rsp), %xmm3
        divsd   0x250(%rsp), %xmm3
        movsd   %xmm3, 0x1E0(%rsp)
        movsd   0x170(%rsp), %xmm3
        mulsd   0x240(%rsp), %xmm3
        divsd   0x250(%rsp), %xmm3
        movsd   %xmm3, 0x1E8(%rsp)
        movsd   0x178(%rsp), %xmm3
        mulsd   0x240(%rsp), %xmm3
        divsd   0x250(%rsp), %xmm3
        movsd   0x230(%rsp), %xmm4
        mulsd   0x228(%rsp), %xmm4
        movsd   0x0D0(%rsp), %xmm5
        mulsd   0x0B8(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        divsd   0x250(%rsp), %xmm4
        addsd   %xmm4, %xmm3
        movsd   %xmm3, 0x1F0(%rsp)
        leaq    0x158(%rsp), %rsi
        leaq    0x1A8(%rsp), %rdi
        movsd   0x220(%rsp), %xmm0

.Lusfin:
        xorl    %ecx, %ecx
.Lusloop:
        movsd   (%rsi,%rcx,8), %xmm1
        movsd   0x1D0(%rsp,%rcx,8), %xmm2
        subsd   %xmm1, %xmm2
        mulsd   %xmm0, %xmm2
        movsd   (%rdi,%rcx,8), %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lusloop
        jmp     .Lvisc

        /* ------------------ HLL ------------------ */
.Lhll:
        xorpd   %xmm0, %xmm0
        movsd   0x218(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        ja      .LcopyFL                    /* SL > 0 */
        comisd  0x220(%rsp), %xmm0
        ja      .LcopyFR                    /* SR < 0 */

        movsd   0x218(%rsp), %xmm3
        movsd   0x220(%rsp), %xmm4
        movaps  %xmm4, %xmm5
        subsd   %xmm3, %xmm5
        movaps  %xmm4, %xmm6
        mulsd   %xmm3, %xmm6
        xorl    %ecx, %ecx
.Lhllloop:
        movsd   0x180(%rsp,%rcx,8), %xmm1
        movsd   0x1A8(%rsp,%rcx,8), %xmm2
        movsd   0x130(%rsp,%rcx,8), %xmm7
        movsd   0x158(%rsp,%rcx,8), %xmm8
        movaps  %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movaps  %xmm3, %xmm10
        mulsd   %xmm2, %xmm10
        subsd   %xmm10, %xmm9
        subsd   %xmm7, %xmm8
        mulsd   %xmm6, %xmm8
        addsd   %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        movsd   %xmm9, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lhllloop
        jmp     .Lvisc

        /* ------------------ flux copies ------------------ */
.LcopyFL:
        xorl    %ecx, %ecx
.LcopyFLl:
        movsd   0x180(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .LcopyFLl
        jmp     .Lvisc

.LcopyFR:
        xorl    %ecx, %ecx
.LcopyFRl:
        movsd   0x1A8(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .LcopyFRl
        jmp     .Lvisc

.LzeroF:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r11)
        movsd   %xmm0, 8(%r11)
        movsd   %xmm0, 16(%r11)
        movsd   %xmm0, 24(%r11)
        movsd   %xmm0, 32(%r11)

        /* ------------------ artificial viscosity ------------------ */
.Lvisc:
        imulq   $56, %rbx, %rax
        addq    %r12, %rax
        leaq    -56(%rax), %rdx             /* a = &Q(c-1,0) */

        movsd   8(%rdx), %xmm0
        subsd   8(%rax), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   0x018(%rsp), %xmm0          /* avisc */

        movsd   8(%rdx), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rdx), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rdx), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   (%rdx), %xmm2
        mulsd   .Lq50(%rip), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   48(%rdx), %xmm2             /* ea */

        movsd   8(%rax), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%rax), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%rax), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   (%rax), %xmm4
        mulsd   .Lq50(%rip), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   48(%rax), %xmm4             /* eb */

        movsd   (%rdx), %xmm5
        subsd   (%rax), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   (%r11), %xmm5
        movsd   %xmm5, (%r11)

        movsd   (%rdx), %xmm5
        mulsd   8(%rdx), %xmm5
        movsd   (%rax), %xmm6
        mulsd   8(%rax), %xmm6
        subsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        addsd   8(%r11), %xmm5
        movsd   %xmm5, 8(%r11)

        movsd   (%rdx), %xmm5
        mulsd   16(%rdx), %xmm5
        movsd   (%rax), %xmm6
        mulsd   16(%rax), %xmm6
        subsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        addsd   16(%r11), %xmm5
        movsd   %xmm5, 16(%r11)

        movsd   (%rdx), %xmm5
        mulsd   24(%rdx), %xmm5
        movsd   (%rax), %xmm6
        mulsd   24(%rax), %xmm6
        subsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        addsd   24(%r11), %xmm5
        movsd   %xmm5, 24(%r11)

        subsd   %xmm4, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   32(%r11), %xmm2
        movsd   %xmm2, 32(%r11)

        /* ------------------ next cell ------------------ */
.Lnext:
        movsd   0x0F0(%rsp), %xmm0
        movsd   %xmm0, 0x070(%rsp)
        movsd   0x0F8(%rsp), %xmm0
        movsd   %xmm0, 0x078(%rsp)
        movsd   0x100(%rsp), %xmm0
        movsd   %xmm0, 0x080(%rsp)
        movsd   0x108(%rsp), %xmm0
        movsd   %xmm0, 0x088(%rsp)
        movsd   0x110(%rsp), %xmm0
        movsd   %xmm0, 0x090(%rsp)
        movsd   0x118(%rsp), %xmm0
        movsd   %xmm0, 0x098(%rsp)
        movsd   0x120(%rsp), %xmm0
        movsd   %xmm0, 0x0A0(%rsp)

        incq    %rbx
        cmpq    %r15, %rbx
        jle     .Lloop

        addq    $0x280, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spark_faceflux, .-spark_faceflux
