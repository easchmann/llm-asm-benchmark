/*  spark_faceflux -- x86-64, GNU assembler (AT&T), System V ABI.
 *
 *  Stack frame layout (offsets relative to %rbp):
 *     prevp[7]    -128 + 8*i   (0..6)
 *     qm[7]       -192 + 8*i
 *     qp[7]       -256 + 8*i
 *     UL[5]       -320 + 8*i
 *     UR[5]       -384 + 8*i
 *     FL[5]       -448 + 8*i
 *     FR[5]       -512 + 8*i
 *     US[5]       -576 + 8*i
 *     tiny        -584   smalldens -592  smallpres -600  cvisc -608
 *     hybrid      -616
 *     fden        -624   k1312 -632  k26 -640  k76 -648
 *     k116        -656   k16   -664  k56 -672
 *     f           -680   b1 -688  b2 -696  b3 -704  tau -712
 *     SR          -720   SL -728
 *     F[5]        -768 + 8*i
 *     hll         -776
 *
 *  Q(i,v) = q[7*(i+4)+v]  ->  &Q(i,0) = q + 56*(i+4)
 *
 *  In .Lflux_final, U = &UL[0] = -320(%rbp) and FF = &FL[0] = -448(%rbp)
 *  so FF = U - 128 (byte offset).  Likewise UR = -384(%rbp), FR = -512(%rbp),
 *  also FF = U - 128.  So the load of FF[v] must be `-128(%rdi,%rcx,8)`.
 */

        .text
        .p2align 4
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $776, %rsp

        /* ---- save arguments ---- */
        movq    %rdi, %rbx                 /* rbx = n            */
        movq    %rsi, %r12                 /* r12 = q            */
        movq    %rdx, %r13                 /* r13 = shock        */
        movq    %rcx, -616(%rbp)           /* hybrid             */
        movsd   %xmm0, -584(%rbp)          /* tiny               */
        movsd   %xmm1, -592(%rbp)          /* smalldens          */
        movsd   %xmm2, -600(%rbp)          /* smallpres          */
        movsd   %xmm3, -608(%rbp)          /* cvisc              */
        movq    %r8, %r14                  /* r14 = flux         */

        /* ---- compile-time style constants, computed in double ---- */
        movsd   .LC_p85(%rip), %xmm0       /* 0.85 - 0.75        */
        subsd   .LC_p75(%rip), %xmm0
        movsd   %xmm0, -624(%rbp)

        movsd   .LC_13(%rip), %xmm0        /* 13.0 / 12.0        */
        divsd   .LC_12(%rip), %xmm0
        movsd   %xmm0, -632(%rbp)

        movsd   .LC_2(%rip), %xmm0         /* 2.0 / 6.0          */
        divsd   .LC_6(%rip), %xmm0
        movsd   %xmm0, -640(%rbp)

        movsd   .LC_7(%rip), %xmm0         /* -7.0 / 6.0         */
        divsd   .LC_6(%rip), %xmm0
        movsd   .LC_0(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -648(%rbp)

        movsd   .LC_11(%rip), %xmm0        /* 11.0 / 6.0         */
        divsd   .LC_6(%rip), %xmm0
        movsd   %xmm0, -656(%rbp)

        movsd   .LC_1(%rip), %xmm0         /* -1.0 / 6.0         */
        divsd   .LC_6(%rip), %xmm0
        movsd   .LC_0(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -664(%rbp)

        movsd   .LC_5(%rip), %xmm0         /* 5.0 / 6.0          */
        divsd   .LC_6(%rip), %xmm0
        movsd   %xmm0, -672(%rbp)

        /* ================= main loop over c = -1 .. n ================= */
        movq    $-1, %r15
.Lc_loop:
        cmpq    %rbx, %r15
        jg      .Ldone

        /* ------------------------- flattening(q,c) ------------------- */
        movsd   .LC_1(%rip), %xmm15        /* m = 1.0            */
        movq    %r15, %rax
        decq    %rax                       /* ii = c-1           */
.Lflat_ii:
        leaq    4(%rax), %rcx
        imulq   $56, %rcx, %rcx
        addq    %r12, %rcx                 /* &Q(ii,0)           */

        movsd   88(%rcx), %xmm0            /* Q(ii+1,PRES)       */
        subsd   -24(%rcx), %xmm0           /* - Q(ii-1,PRES)     */
        movsd   144(%rcx), %xmm1           /* Q(ii+2,PRES)       */
        subsd   -80(%rcx), %xmm1           /* - Q(ii-2,PRES)     */

        movq    .LC_abs(%rip), %xmm14      /* abs mask           */
        andpd   %xmm14, %xmm0
        andpd   %xmm14, %xmm1              /* ad, ad2            */

        movsd   .LC_1e99(%rip), %xmm2
        movsd   %xmm1, %xmm3
        ucomisd %xmm2, %xmm3               /* ad2 > 1e-99        */
        ja      .Lflat_den
        movsd   %xmm2, %xmm3
.Lflat_den:
        movsd   %xmm0, %xmm4
        divsd   %xmm3, %xmm4               /* beta               */

        movsd   40(%rcx), %xmm5            /* Q(ii,GAMC)         */
        mulsd   32(%rcx), %xmm5            /* * Q(ii,PRES)       */
        movsd   %xmm0, %xmm6
        divsd   %xmm5, %xmm6               /* z                  */

        movsd   .LC_p85(%rip), %xmm7       /* 0.85               */
        subsd   %xmm4, %xmm7               /* 0.85 - beta        */
        divsd   -624(%rbp), %xmm7          /* / (0.85-0.75)      */
        minsd   .LC_1(%rip), %xmm7
        maxsd   .LC_0(%rip), %xmm7         /* f in [0,1]         */

        movsd   64(%rcx), %xmm8            /* Q(ii+1,VELX)       */
        ucomisd -48(%rcx), %xmm8           /* vs Q(ii-1,VELX)    */
        jae     .Lflat_one
        movsd   .LC_p75(%rip), %xmm9
        subsd   %xmm6, %xmm9
        divsd   .LC_half(%rip), %xmm9      /* fz                  */
        minsd   .LC_1(%rip), %xmm9
        maxsd   .LC_0(%rip), %xmm9
        maxsd   %xmm9, %xmm7               /* f = max(f,fz)      */
        jmp     .Lflat_m
.Lflat_one:
        movsd   .LC_1(%rip), %xmm7
.Lflat_m:
        minsd   %xmm7, %xmm15              /* m = min(m,f)       */
        incq    %rax
        leaq    1(%r15), %rdx
        cmpq    %rdx, %rax
        jle     .Lflat_ii
        movsd   %xmm15, -680(%rbp)         /* save f             */

        /* ------------------------- reconstruct(q,c,f,..) ------------ */
        leaq    4(%r15), %rax
        imulq   $56, %rax, %rax
        addq    %r12, %rax                 /* &Q(c,0)            */
        movq    %rax, %r8
        subq    $112, %r8                  /* &Q(c-2,0)          */
        movq    %rax, %r9
        subq    $56, %r9                   /* &Q(c-1,0)          */
        movq    %rax, %r10                 /* &Q(c,0)            */
        leaq    56(%rax), %r11             /* &Q(c+1,0)          */
        leaq    112(%rax), %rsi            /* &Q(c+2,0)          */
        movq    .LC_abs(%rip), %xmm14      /* abs mask           */

        xorq    %rcx, %rcx                 /* v = 0 ... 6        */
.Lrec_v:
        movsd   (%r8,%rcx,8), %xmm0        /* s0                 */
        movsd   (%r9,%rcx,8), %xmm1        /* s1                 */
        movsd   (%r10,%rcx,8), %xmm2       /* s2                 */
        movsd   (%r11,%rcx,8), %xmm3       /* s3                 */
        movsd   (%rsi,%rcx,8), %xmm4       /* s4                 */

        /* --- b1 --- */
        movsd   .LC_2(%rip), %xmm5
        mulsd   %xmm1, %xmm5               /* 2.0*s1             */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6               /* s0 - 2*s1          */
        addsd   %xmm2, %xmm6               /* + s2 = t           */
        movsd   .LC_4(%rip), %xmm7
        mulsd   %xmm1, %xmm7               /* 4.0*s1             */
        movsd   %xmm0, %xmm8
        subsd   %xmm7, %xmm8               /* s0 - 4.0*s1        */
        movsd   .LC_3(%rip), %xmm9
        mulsd   %xmm2, %xmm9               /* 3.0*s2             */
        addsd   %xmm9, %xmm8               /* + 3*s2 = u         */
        mulsd   %xmm6, %xmm6               /* t*t                */
        mulsd   -632(%rbp), %xmm6          /* (13/12)*(t*t)      */
        mulsd   %xmm8, %xmm8               /* u*u                */
        mulsd   .LC_p25(%rip), %xmm8       /* 0.25*u*u           */
        addsd   %xmm8, %xmm6
        movsd   %xmm6, -688(%rbp)          /* b1                 */

        /* --- b2 --- */
        movsd   .LC_2(%rip), %xmm5
        mulsd   %xmm2, %xmm5               /* 2.0*s2             */
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6               /* s1-2*s2            */
        addsd   %xmm3, %xmm6               /* + s3 = t           */
        movsd   %xmm1, %xmm7
        subsd   %xmm3, %xmm7               /* u = s1 - s3        */
        mulsd   %xmm6, %xmm6
        mulsd   -632(%rbp), %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   .LC_p25(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, -696(%rbp)          /* b2                 */

        /* --- b3 --- */
        movsd   .LC_2(%rip), %xmm5
        mulsd   %xmm3, %xmm5               /* 2.0*s3             */
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6               /* s2 - 2*s3          */
        addsd   %xmm4, %xmm6               /* + s4 = t           */
        movsd   .LC_3(%rip), %xmm7
        mulsd   %xmm2, %xmm7               /* 3.0*s2             */
        movsd   .LC_4(%rip), %xmm8
        mulsd   %xmm3, %xmm8               /* 4.0*s3             */
        subsd   %xmm8, %xmm7               /* 3*s2 - 4*s3        */
        addsd   %xmm4, %xmm7               /* + s4 = u           */
        mulsd   %xmm6, %xmm6
        mulsd   -632(%rbp), %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   .LC_p25(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, -704(%rbp)          /* b3                 */

        /* --- tau = |b1 - b3|, then modify b1..b3 --- */
        movsd   -688(%rbp), %xmm0
        subsd   -704(%rbp), %xmm0
        andpd   %xmm14, %xmm0              /* |b1-b3|            */
        movsd   %xmm0, -712(%rbp)          /* tau                */

        movsd   -688(%rbp), %xmm1
        addsd   .LC_1e36(%rip), %xmm1
        movsd   -712(%rbp), %xmm2
        divsd   %xmm1, %xmm2
        addsd   .LC_1(%rip), %xmm2
        movsd   %xmm2, -688(%rbp)

        movsd   -696(%rbp), %xmm1
        addsd   .LC_1e36(%rip), %xmm1
        movsd   -712(%rbp), %xmm2
        divsd   %xmm1, %xmm2
        addsd   .LC_1(%rip), %xmm2
        movsd   %xmm2, -696(%rbp)

        movsd   -704(%rbp), %xmm1
        addsd   .LC_1e36(%rip), %xmm1
        movsd   -712(%rbp), %xmm2
        divsd   %xmm1, %xmm2
        addsd   .LC_1(%rip), %xmm2
        movsd   %xmm2, -704(%rbp)

        /* --- up: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3 --- */
        movsd   -688(%rbp), %xmm0
        mulsd   .LC_p1(%rip), %xmm0
        movsd   -696(%rbp), %xmm1
        mulsd   .LC_p6(%rip), %xmm1
        movsd   -704(%rbp), %xmm2
        mulsd   .LC_p3(%rip), %xmm2
        movsd   %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        movsd   .LC_1(%rip), %xmm4
        divsd   %xmm3, %xmm4              /* inv                 */
        mulsd   %xmm4, %xmm0              /* ca1 = inv*a1        */
        mulsd   %xmm4, %xmm1              /* ca2                 */
        mulsd   %xmm4, %xmm2              /* ca3                 */

        movsd   -640(%rbp), %xmm5         /* k26                 */
        mulsd   (%r8,%rcx,8), %xmm5       /* k26*s0              */
        movsd   -648(%rbp), %xmm6         /* k76 = -7/6          */
        mulsd   (%r9,%rcx,8), %xmm6
        addsd   %xmm6, %xmm5
        movsd   -656(%rbp), %xmm6         /* k116                */
        mulsd   (%r10,%rcx,8), %xmm6
        addsd   %xmm6, %xmm5              /* P0                  */
        mulsd   %xmm0, %xmm5              /* term1               */

        movsd   -664(%rbp), %xmm6         /* k16 = -1/6          */
        mulsd   (%r9,%rcx,8), %xmm6
        movsd   -672(%rbp), %xmm7         /* k56                 */
        mulsd   (%r10,%rcx,8), %xmm7
        addsd   %xmm7, %xmm6
        movsd   -640(%rbp), %xmm7
        mulsd   (%r11,%rcx,8), %xmm7
        addsd   %xmm7, %xmm6              /* P1                  */
        mulsd   %xmm1, %xmm6              /* term2               */
        addsd   %xmm6, %xmm5

        movsd   -640(%rbp), %xmm6
        mulsd   (%r10,%rcx,8), %xmm6
        movsd   -672(%rbp), %xmm7
        mulsd   (%r11,%rcx,8), %xmm7
        addsd   %xmm7, %xmm6
        movsd   -664(%rbp), %xmm7
        mulsd   (%rsi,%rcx,8), %xmm7
        addsd   %xmm7, %xmm6              /* P2                  */
        mulsd   %xmm2, %xmm6              /* term3               */
        addsd   %xmm6, %xmm5              /* up                  */

        movsd   -680(%rbp), %xmm8         /* f                   */
        mulsd   %xmm8, %xmm5              /* f*up                */
        movsd   .LC_1(%rip), %xmm9
        subsd   %xmm8, %xmm9              /* 1.0 - f             */
        mulsd   (%r10,%rcx,8), %xmm9      /* (1-f)*s2            */
        addsd   %xmm9, %xmm5
        movsd   %xmm5, %xmm13             /* up                  */

        /* --- um: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 --- */
        movsd   -688(%rbp), %xmm0
        mulsd   .LC_p3(%rip), %xmm0
        movsd   -696(%rbp), %xmm1
        mulsd   .LC_p6(%rip), %xmm1
        movsd   -704(%rbp), %xmm2
        mulsd   .LC_p1(%rip), %xmm2
        movsd   %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        movsd   .LC_1(%rip), %xmm4
        divsd   %xmm3, %xmm4              /* inv                 */
        mulsd   %xmm4, %xmm0
        mulsd   %xmm4, %xmm1
        mulsd   %xmm4, %xmm2

        movsd   -664(%rbp), %xmm5         /* k16 = -1/6          */
        mulsd   (%r8,%rcx,8), %xmm5
        movsd   -672(%rbp), %xmm6         /* k56                 */
        mulsd   (%r9,%rcx,8), %xmm6
        addsd   %xmm6, %xmm5
        movsd   -640(%rbp), %xmm6         /* k26                 */
        mulsd   (%r10,%rcx,8), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5

        movsd   -640(%rbp), %xmm6
        mulsd   (%r9,%rcx,8), %xmm6
        movsd   -672(%rbp), %xmm7
        mulsd   (%r10,%rcx,8), %xmm7
        addsd   %xmm7, %xmm6
        movsd   -664(%rbp), %xmm7
        mulsd   (%r11,%rcx,8), %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm6, %xmm5

        movsd   -656(%rbp), %xmm6         /* k116                */
        mulsd   (%r10,%rcx,8), %xmm6
        movsd   -648(%rbp), %xmm7         /* k76 = -7/6          */
        mulsd   (%r11,%rcx,8), %xmm7
        addsd   %xmm7, %xmm6
        movsd   -640(%rbp), %xmm7
        mulsd   (%rsi,%rcx,8), %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5              /* um                  */

        movsd   -680(%rbp), %xmm8         /* f                   */
        mulsd   %xmm8, %xmm5
        movsd   .LC_1(%rip), %xmm9
        subsd   %xmm8, %xmm9
        mulsd   (%r10,%rcx,8), %xmm9
        addsd   %xmm9, %xmm5
        movsd   %xmm5, %xmm15             /* um                  */

        /* --- limiter: if ((up-s2)*(s2-um) <= 0) { up=um=s2; } --- */
        movsd   (%r10,%rcx,8), %xmm12     /* s2                  */
        movsd   %xmm13, %xmm0
        subsd   %xmm12, %xmm0             /* up - s2             */
        movsd   %xmm12, %xmm1
        subsd   %xmm15, %xmm1             /* s2 - um             */
        mulsd   %xmm1, %xmm0
        ucomisd .LC_0(%rip), %xmm0
        jp      .Lrec_store
        ja      .Lrec_store
        movsd   %xmm12, %xmm13
        movsd   %xmm12, %xmm15
.Lrec_store:
        leaq    -256(%rbp), %rax
        movsd   %xmm13, (%rax,%rcx,8)     /* qp[v]               */
        leaq    -192(%rbp), %rax
        movsd   %xmm15, (%rax,%rcx,8)     /* qm[v]               */
        incq    %rcx
        cmpq    $7, %rcx
        jl      .Lrec_v

        /* --- floor of density / pressure --- */
        leaq    -256(%rbp), %rax
        movsd   (%rax), %xmm0
        maxsd   -592(%rbp), %xmm0
        movsd   %xmm0, (%rax)
        movsd   32(%rax), %xmm0
        maxsd   -600(%rbp), %xmm0
        movsd   %xmm0, 32(%rax)
        leaq    -192(%rbp), %rax
        movsd   (%rax), %xmm0
        maxsd   -592(%rbp), %xmm0
        movsd   %xmm0, (%rax)
        movsd   32(%rax), %xmm0
        maxsd   -600(%rbp), %xmm0
        movsd   %xmm0, 32(%rax)

        /* ------------------------ if (c >= 0) ----------------------- */
        cmpq    $0, %r15
        jl      .Lskip_flux

        /* hll = hybrid && (shock[c] || shock[c+1]) */
        movq    -616(%rbp), %rax
        testq   %rax, %rax
        jz      .Lhll0
        movq    (%r13,%r15,8), %rax
        testq   %rax, %rax
        jnz     .Lhll1
        movq    8(%r13,%r15,8), %rax
        testq   %rax, %rax
        jnz     .Lhll1
.Lhll0:
        movq    $0, -776(%rbp)
        jmp     .Lriem
.Lhll1:
        movq    $1, -776(%rbp)
.Lriem:

        /* ---- tiny / positive test ---- */
        movsd   -128(%rbp), %xmm0         /* rL                  */
        ucomisd -584(%rbp), %xmm0
        jae     .Lt2
        ucomisd .LC_0(%rip), %xmm0
        ja      .Lzero_out
.Lt2:
        movsd   -192(%rbp), %xmm0         /* rR                  */
        ucomisd -584(%rbp), %xmm0
        jae     .Lt3
        ucomisd .LC_0(%rip), %xmm0
        ja      .Lzero_out
.Lt3:
        movsd   -96(%rbp), %xmm0          /* pL                  */
        ucomisd -584(%rbp), %xmm0
        jae     .Lt4
        ucomisd .LC_0(%rip), %xmm0
        ja      .Lzero_out
.Lt4:
        movsd   -160(%rbp), %xmm0         /* pR                  */
        ucomisd -584(%rbp), %xmm0
        jae     .Lt5
        ucomisd .LC_0(%rip), %xmm0
        ja      .Lzero_out
.Lt5:

        /* ---- sound speeds and wave bounds ---- */
        movsd   -88(%rbp), %xmm0          /* L[GAMC]             */
        mulsd   -96(%rbp), %xmm0
        divsd   -128(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0              /* cL                  */
        movsd   -152(%rbp), %xmm1         /* R[GAMC]             */
        mulsd   -160(%rbp), %xmm1
        divsd   -192(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1              /* cR                  */

        movsd   -120(%rbp), %xmm2         /* uL                  */
        subsd   %xmm0, %xmm2
        movsd   -184(%rbp), %xmm3         /* uR                  */
        subsd   %xmm1, %xmm3
        movsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4              /* SL                  */
        movsd   %xmm4, -728(%rbp)

        movsd   -120(%rbp), %xmm5
        addsd   %xmm0, %xmm5
        movsd   -184(%rbp), %xmm6
        addsd   %xmm1, %xmm6
        movsd   %xmm5, %xmm7
        maxsd   %xmm6, %xmm7              /* SR                  */
        movsd   %xmm7, -720(%rbp)

        /* ---- u2L, u2R ---- */
        movsd   -120(%rbp), %xmm8
        mulsd   %xmm8, %xmm8
        movsd   -112(%rbp), %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        movsd   -104(%rbp), %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8              /* u2L                 */

        movsd   -184(%rbp), %xmm9
        mulsd   %xmm9, %xmm9
        movsd   -176(%rbp), %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        movsd   -168(%rbp), %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9             /* u2R                 */

        /* ---- UL ---- */
        movsd   -128(%rbp), %xmm0         /* rL                  */
        movsd   %xmm0, -320(%rbp)
        movsd   -120(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, -312(%rbp)
        movsd   -112(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, -304(%rbp)
        movsd   -104(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, -296(%rbp)
        movsd   .LC_half(%rip), %xmm4
        mulsd   %xmm0, %xmm4
        mulsd   %xmm8, %xmm4
        addsd   -80(%rbp), %xmm4
        movsd   %xmm4, -288(%rbp)

        /* ---- UR ---- */
        movsd   -192(%rbp), %xmm0         /* rR                  */
        movsd   %xmm0, -384(%rbp)
        movsd   -184(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, -376(%rbp)
        movsd   -176(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, -368(%rbp)
        movsd   -168(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, -360(%rbp)
        movsd   .LC_half(%rip), %xmm4
        mulsd   %xmm0, %xmm4
        mulsd   %xmm9, %xmm4
        addsd   -144(%rbp), %xmm4
        movsd   %xmm4, -352(%rbp)

        /* ---- FL ---- */
        movsd   -128(%rbp), %xmm0
        mulsd   -120(%rbp), %xmm0         /* FL[0] = rL*uL       */
        movsd   %xmm0, -448(%rbp)
        movsd   %xmm0, %xmm1
        mulsd   -120(%rbp), %xmm1
        addsd   -96(%rbp), %xmm1
        movsd   %xmm1, -440(%rbp)
        movsd   %xmm0, %xmm1
        mulsd   -112(%rbp), %xmm1
        movsd   %xmm1, -432(%rbp)
        movsd   %xmm0, %xmm1
        mulsd   -104(%rbp), %xmm1
        movsd   %xmm1, -424(%rbp)
        movsd   -288(%rbp), %xmm1
        addsd   -96(%rbp), %xmm1
        mulsd   -120(%rbp), %xmm1
        movsd   %xmm1, -416(%rbp)

        /* ---- FR ---- */
        movsd   -192(%rbp), %xmm0
        mulsd   -184(%rbp), %xmm0         /* FR[0] = rR*uR       */
        movsd   %xmm0, -512(%rbp)
        movsd   %xmm0, %xmm1
        mulsd   -184(%rbp), %xmm1
        addsd   -160(%rbp), %xmm1
        movsd   %xmm1, -504(%rbp)
        movsd   %xmm0, %xmm1
        mulsd   -176(%rbp), %xmm1
        movsd   %xmm1, -496(%rbp)
        movsd   %xmm0, %xmm1
        mulsd   -168(%rbp), %xmm1
        movsd   %xmm1, -488(%rbp)
        movsd   -352(%rbp), %xmm1
        addsd   -160(%rbp), %xmm1
        mulsd   -184(%rbp), %xmm1
        movsd   %xmm1, -480(%rbp)

        /* ---- select solver ---- */
        movq    -776(%rbp), %rax
        testq   %rax, %rax
        jnz     .Lhll

        /* non-HLL */
        movsd   -728(%rbp), %xmm0         /* SL                  */
        ucomisd .LC_0(%rip), %xmm0
        jae     .LtakeL
        jmp     .Lstar

.Lhll:
        movsd   -728(%rbp), %xmm0
        ucomisd .LC_0(%rip), %xmm0
        ja      .LtakeL                   /* SL > 0              */
        movsd   -720(%rbp), %xmm0
        ucomisd .LC_0(%rip), %xmm0
        jb      .LtakeR                   /* SR < 0              */
        /* HLL average */
        movsd   -720(%rbp), %xmm0
        subsd   -728(%rbp), %xmm0         /* SR - SL             */
        movsd   %xmm0, %xmm7
        movsd   -720(%rbp), %xmm8
        mulsd   -728(%rbp), %xmm8         /* SR*SL               */
        xorq    %rcx, %rcx
.Lhll_v:
        movsd   -320(%rbp,%rcx,8), %xmm1  /* UL[v]               */
        movsd   -384(%rbp,%rcx,8), %xmm2  /* UR[v]               */
        subsd   %xmm1, %xmm2
        mulsd   %xmm8, %xmm2              /* SR*SL*(UR-UL)       */
        movsd   -448(%rbp,%rcx,8), %xmm3  /* FL[v]               */
        mulsd   -720(%rbp), %xmm3         /* SR*FL[v]            */
        movsd   -512(%rbp,%rcx,8), %xmm4  /* FR[v]               */
        mulsd   -728(%rbp), %xmm4         /* SL*FR[v]            */
        subsd   %xmm4, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm7, %xmm3
        movsd   %xmm3, -768(%rbp,%rcx,8)  /* F[v]                */
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lhll_v
        jmp     .Lriem_out

.Lstar:
        /* nR = SR-uR, nL = SL-uL */
        movsd   -720(%rbp), %xmm0
        subsd   -184(%rbp), %xmm0         /* nR (xmm0)           */
        movsd   -728(%rbp), %xmm2
        subsd   -120(%rbp), %xmm2         /* nL (xmm2)           */

        movsd   -512(%rbp), %xmm1         /* FR[0] = rR*uR       */
        mulsd   %xmm0, %xmm1
        movsd   -448(%rbp), %xmm3         /* FL[0] = rL*uL       */
        mulsd   %xmm2, %xmm3
        subsd   %xmm3, %xmm1
        addsd   -96(%rbp), %xmm1
        subsd   -160(%rbp), %xmm1         /* numerator           */

        movsd   -192(%rbp), %xmm4
        mulsd   %xmm0, %xmm4              /* rR*nR               */
        movsd   -128(%rbp), %xmm5
        mulsd   %xmm2, %xmm5              /* rL*nL               */
        subsd   %xmm5, %xmm4              /* denominator         */
        divsd   %xmm4, %xmm1              /* qs (xmm1)           */

        movsd   -728(%rbp), %xmm3
        subsd   %xmm1, %xmm3              /* dL (xmm3)           */
        movsd   -720(%rbp), %xmm4
        subsd   %xmm1, %xmm4              /* dR (xmm4)           */

        movsd   %xmm1, %xmm5
        subsd   -120(%rbp), %xmm5         /* qs - uL             */
        movsd   -128(%rbp), %xmm6
        mulsd   %xmm2, %xmm6              /* rL*nL               */
        mulsd   %xmm5, %xmm6
        addsd   -96(%rbp), %xmm6          /* ps (xmm6)           */

        ucomisd .LC_0(%rip), %xmm1
        jae     .LqL                      /* qs >= 0             */
        movsd   -720(%rbp), %xmm5
        ucomisd .LC_0(%rip), %xmm5
        jae     .LqR                      /* SR >= 0             */
        jmp     .LtakeR

.LqL:
        movsd   -320(%rbp), %xmm8         /* UL[0]               */
        mulsd   %xmm2, %xmm8
        divsd   %xmm3, %xmm8
        movsd   %xmm8, -576(%rbp)         /* US[0]               */
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, -568(%rbp)         /* US[1]               */
        movsd   -304(%rbp), %xmm8
        mulsd   %xmm2, %xmm8
        divsd   %xmm3, %xmm8
        movsd   %xmm8, -560(%rbp)         /* US[2]               */
        movsd   -296(%rbp), %xmm8
        mulsd   %xmm2, %xmm8
        divsd   %xmm3, %xmm8
        movsd   %xmm8, -552(%rbp)         /* US[3]               */
        movsd   -288(%rbp), %xmm8         /* UL[4]               */
        mulsd   %xmm2, %xmm8
        divsd   %xmm3, %xmm8
        movsd   %xmm6, %xmm9
        mulsd   %xmm1, %xmm9              /* ps*qs               */
        movsd   -96(%rbp), %xmm10
        mulsd   -120(%rbp), %xmm10        /* pL*uL               */
        subsd   %xmm10, %xmm9
        divsd   %xmm3, %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, -544(%rbp)         /* US[4]               */
        movsd   -728(%rbp), %xmm13        /* S = SL              */
        leaq    -320(%rbp), %rdi          /* U = UL              */
        jmp     .Lflux_final

.LqR:
        movsd   -384(%rbp), %xmm8         /* UR[0]               */
        mulsd   %xmm0, %xmm8
        divsd   %xmm4, %xmm8
        movsd   %xmm8, -576(%rbp)         /* US[0]               */
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, -568(%rbp)         /* US[1]               */
        movsd   -368(%rbp), %xmm8
        mulsd   %xmm0, %xmm8
        divsd   %xmm4, %xmm8
        movsd   %xmm8, -560(%rbp)         /* US[2]               */
        movsd   -360(%rbp), %xmm8
        mulsd   %xmm0, %xmm8
        divsd   %xmm4, %xmm8
        movsd   %xmm8, -552(%rbp)         /* US[3]               */
        movsd   -352(%rbp), %xmm8         /* UR[4]               */
        mulsd   %xmm0, %xmm8
        divsd   %xmm4, %xmm8
        movsd   %xmm6, %xmm9
        mulsd   %xmm1, %xmm9              /* ps*qs               */
        movsd   -160(%rbp), %xmm10
        mulsd   -184(%rbp), %xmm10        /* pR*uR               */
        subsd   %xmm10, %xmm9
        divsd   %xmm4, %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, -544(%rbp)         /* US[4]               */
        movsd   -720(%rbp), %xmm13        /* S = SR              */
        leaq    -384(%rbp), %rdi          /* U = UR              */
        jmp     .Lflux_final

        /* F[v] = FF[v] + S*(US[v] - U[v])
         * U is pointed to by %rdi (%rdi = rbp-320 for UL, rbp-384 for UR).
         * The companion flux array FL/FR sits at U-128 bytes
         * (FL starts at rbp-448 = UL-128; FR starts at rbp-512 = UR-128).
         */
.Lflux_final:
        xorq    %rcx, %rcx
.Lflux_v:
        movsd   -576(%rbp,%rcx,8), %xmm1
        subsd   (%rdi,%rcx,8), %xmm1
        mulsd   %xmm13, %xmm1
        addsd   -128(%rdi,%rcx,8), %xmm1   /* load FF[v] correctly */
        movsd   %xmm1, -768(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lflux_v
        jmp     .Lriem_out

.LtakeL:
        movq    -448(%rbp), %rax
        movq    %rax, -768(%rbp)
        movq    -440(%rbp), %rax
        movq    %rax, -760(%rbp)
        movq    -432(%rbp), %rax
        movq    %rax, -752(%rbp)
        movq    -424(%rbp), %rax
        movq    %rax, -744(%rbp)
        movq    -416(%rbp), %rax
        movq    %rax, -736(%rbp)
        jmp     .Lriem_out

.LtakeR:
        movq    -512(%rbp), %rax
        movq    %rax, -768(%rbp)
        movq    -504(%rbp), %rax
        movq    %rax, -760(%rbp)
        movq    -496(%rbp), %rax
        movq    %rax, -752(%rbp)
        movq    -488(%rbp), %rax
        movq    %rax, -744(%rbp)
        movq    -480(%rbp), %rax
        movq    %rax, -736(%rbp)
        jmp     .Lriem_out

.Lzero_out:
        movq    $0, -768(%rbp)
        movq    $0, -760(%rbp)
        movq    $0, -752(%rbp)
        movq    $0, -744(%rbp)
        movq    $0, -736(%rbp)

.Lriem_out:
        /* -------- artificial viscosity, write flux[5c+v] -------- */
        leaq    4(%r15), %r10
        imulq   $56, %r10, %r10
        addq    %r12, %r10                /* b = &Q(c,0)         */
        leaq    -56(%r10), %r9            /* a = &Q(c-1,0)       */

        movsd   8(%r9), %xmm0             /* a[VELX]             */
        subsd   8(%r10), %xmm0            /* a[VELX] - b[VELX]   */
        maxsd   .LC_0(%rip), %xmm0        /* d > 0 ? d : 0       */
        mulsd   -608(%rbp), %xmm0         /* avisc               */

        movsd   (%r9), %xmm1              /* a[DENS]             */
        mulsd   .LC_half(%rip), %xmm1
        movsd   8(%r9), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%r9), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%r9), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm2, %xmm1
        addsd   48(%r9), %xmm1            /* ea                  */

        movsd   (%r10), %xmm4
        mulsd   .LC_half(%rip), %xmm4
        movsd   8(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        movsd   16(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   24(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm5, %xmm4
        addsd   48(%r10), %xmm4           /* eb                  */

        imulq   $40, %r15, %r11
        addq    %r14, %r11                /* &flux[5*c]          */

        movsd   -768(%rbp), %xmm2
        movsd   (%r9), %xmm3
        subsd   (%r10), %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%r11)             /* F[0]                */

        movsd   -760(%rbp), %xmm2
        movsd   (%r9), %xmm3
        mulsd   8(%r9), %xmm3
        movsd   (%r10), %xmm5
        mulsd   8(%r10), %xmm5
        subsd   %xmm5, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, 8(%r11)            /* F[1]                */

        movsd   -752(%rbp), %xmm2
        movsd   (%r9), %xmm3
        mulsd   16(%r9), %xmm3
        movsd   (%r10), %xmm5
        mulsd   16(%r10), %xmm5
        subsd   %xmm5, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, 16(%r11)           /* F[2]                */

        movsd   -744(%rbp), %xmm2
        movsd   (%r9), %xmm3
        mulsd   24(%r9), %xmm3
        movsd   (%r10), %xmm5
        mulsd   24(%r10), %xmm5
        subsd   %xmm5, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, 24(%r11)           /* F[3]                */

        movsd   -736(%rbp), %xmm2
        subsd   %xmm4, %xmm1              /* ea - eb             */
        mulsd   %xmm0, %xmm1
        addsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%r11)           /* F[4]                */

.Lskip_flux:
        /* -------- prevp = qp -------- */
        xorq    %rcx, %rcx
.Lcopy:
        movq    -256(%rbp,%rcx,8), %rax
        movq    %rax, -128(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $7, %rcx
        jl      .Lcopy

        incq    %r15
        jmp     .Lc_loop

.Ldone:
        addq    $776, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .p2align 4
.LC_0:      .double 0.0
.LC_1:      .double 1.0
.LC_2:      .double 2.0
.LC_3:      .double 3.0
.LC_4:      .double 4.0
.LC_5:      .double 5.0
.LC_6:      .double 6.0
.LC_7:      .double 7.0
.LC_11:     .double 11.0
.LC_12:     .double 12.0
.LC_13:     .double 13.0
.LC_half:   .double 0.5
.LC_p25:    .double 0.25
.LC_p3:     .double 0.3
.LC_p1:     .double 0.1
.LC_p6:     .double 0.6
.LC_p75:    .double 0.75
.LC_p85:    .double 0.85
.LC_1e36:   .double 1e-36
.LC_1e99:   .double 1e-99
        .p2align 4
.LC_abs:    .quad   0x7fffffffffffffff
            .quad   0
