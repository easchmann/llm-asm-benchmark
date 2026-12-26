/*
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * x86-64, System V ABI, no external calls.
 *
 * Stack frame layout (offsets from %rsp):
 *    0  : prevp[7]
 *   64  : qm[7]
 *  128  : qp[7]
 *  192  : ul[5], 232: ur[5], 272: fl[5], 312: fr[5]
 *  352  : ua[5], 392: ub[5]
 *  440  : tiny, 448: smalldens, 456: smallpres, 464: cvisc
 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
        .balign 16
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $512, %rsp

        movq    %rdi, %r15              /* n                     */
        movq    %rsi, %r12              /* q                     */
        movq    %rdx, %r13              /* shock                 */
        movq    %rcx, %rbp              /* hybrid                */
        movq    %r8,  %rbx              /* flux                  */
        movsd   %xmm0, 440(%rsp)        /* tiny                  */
        movsd   %xmm1, 448(%rsp)        /* smalldens             */
        movsd   %xmm2, 456(%rsp)        /* smallpres             */
        movsd   %xmm3, 464(%rsp)        /* cvisc                 */

        movq    $-1, %r14               /* c = -1 */

/* ============================ main loop ============================ */
.Lloop:
        /* %r10 = &Q(c,0) = q + 56*(c+3) */
        imulq   $56, %r14, %r10
        leaq    168(%r12,%r10), %r10

        /* -------------------- flattening(q,c) -> %xmm6 ----------------- */
        movsd   88(%r10), %xmm0         /* Q(c+1,PRES) */
        subsd   -24(%r10), %xmm0        /* - Q(c-1,PRES)  */
        andpd   .Labs(%rip), %xmm0      /* dp = |dp|      */
        movsd   144(%r10), %xmm1        /* Q(c+2,PRES)    */
        subsd   -80(%r10), %xmm1        /* - Q(c-2,PRES)  */
        andpd   .Labs(%rip), %xmm1      /* dp2 = |dp2|    */
        maxsd   .L1e99(%rip), %xmm1     /* max(dp2,1e-99) */
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* b              */
        movsd   40(%r10), %xmm3         /* GAMC           */
        mulsd   32(%r10), %xmm3         /* * PRES         */
        divsd   %xmm3, %xmm0            /* z              */
        movsd   .L85(%rip), %xmm4
        subsd   %xmm2, %xmm4            /* 0.85 - b       */
        divsd   .L10(%rip), %xmm4       /* a              */
        minsd   .L1(%rip), %xmm4
        xorpd   %xmm5, %xmm5
        maxsd   %xmm5, %xmm4            /* a in [0,1]     */
        movsd   .L1(%rip), %xmm6        /* f = 1.0        */
        movsd   64(%r10), %xmm7         /* Q(c+1,VELX)    */
        ucomisd 8(%r10), %xmm7          /* vs Q(c,VELX)   */
        jae     .Lflat_done
        movsd   .L75(%rip), %xmm7
        subsd   %xmm0, %xmm7            /* 0.75 - z       */
        divsd   .L50(%rip), %xmm7       /* fz             */
        minsd   .L1(%rip), %xmm7
        maxsd   %xmm4, %xmm7            /* max(a,fz)      */
        movsd   %xmm7, %xmm6
.Lflat_done:
        minsd   .L1(%rip), %xmm6        /* f = min(f,1)   */

        /* ------------------------ reconstruct ------------------------- */
        movsd   %xmm6, %xmm15           /* f   */
        movq    %r10, %r11              /* ptr to s2 of current v */
        leaq    64(%rsp), %r9           /* qm  */
        leaq    128(%rsp), %r8          /* qp  */
        movl    $7, %ecx

.Lrec_loop:
        movsd   -112(%r11), %xmm0       /* s0 */
        movsd   -56(%r11), %xmm1        /* s1 */
        movsd   0(%r11), %xmm2          /* s2 */
        movsd   56(%r11), %xmm3         /* s3 */
        movsd   112(%r11), %xmm4        /* s4 */

        /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
        movsd   %xmm1, %xmm5
        mulsd   .L2(%rip), %xmm5        /* 2*s1   */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6            /* t      */
        mulsd   %xmm6, %xmm6            /* t*t    */
        movsd   %xmm6, %xmm8
        movsd   %xmm1, %xmm5
        mulsd   .L4(%rip), %xmm5        /* 4*s1   */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        movsd   %xmm2, %xmm5
        mulsd   .L3(%rip), %xmm5        /* 3*s2   */
        addsd   %xmm5, %xmm6            /* u      */
        mulsd   %xmm6, %xmm6            /* u*u    */
        mulsd   .L1312(%rip), %xmm8     /* (13/12)*t*t */
        mulsd   .L025(%rip), %xmm6      /* 0.25*u*u    */
        addsd   %xmm6, %xmm8            /* b1     */

        /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
        movsd   %xmm2, %xmm5
        mulsd   .L2(%rip), %xmm5        /* 2*s2 */
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6            /* t    */
        mulsd   %xmm6, %xmm6
        movsd   %xmm6, %xmm7
        movsd   %xmm1, %xmm6
        subsd   %xmm3, %xmm6            /* u = s1 - s3 */
        mulsd   %xmm6, %xmm6
        mulsd   .L1312(%rip), %xmm7
        mulsd   .L025(%rip), %xmm6
        addsd   %xmm6, %xmm7            /* b2   */

        /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
        movsd   %xmm3, %xmm5
        mulsd   .L2(%rip), %xmm5        /* 2*s3 */
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6            /* t    */
        mulsd   %xmm6, %xmm6
        movsd   %xmm6, %xmm9
        movsd   %xmm2, %xmm5
        mulsd   .L3(%rip), %xmm5        /* 3*s2 */
        movsd   %xmm3, %xmm6
        mulsd   .L4(%rip), %xmm6        /* 4*s3 */
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5            /* u    */
        mulsd   %xmm5, %xmm5
        mulsd   .L1312(%rip), %xmm9
        mulsd   .L025(%rip), %xmm5
        addsd   %xmm5, %xmm9            /* b3   */

        /* tau = |b1 - b3|  ;  bi = 1 + tau/(bi+1e-36) */
        movsd   %xmm8, %xmm10
        subsd   %xmm9, %xmm10
        andpd   .Labs(%rip), %xmm10     /* tau */
        movsd   %xmm8, %xmm5
        addsd   .L1e36(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, %xmm8            /* b1 */
        movsd   %xmm7, %xmm5
        addsd   .L1e36(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, %xmm7            /* b2 */
        movsd   %xmm9, %xmm5
        addsd   .L1e36(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, %xmm9            /* b3 */

        /* candidate values */
        /* cp1 = (2*s0-7*s1+11*s2)/6 */
        movsd   %xmm0, %xmm6
        mulsd   .L2(%rip), %xmm6
        movsd   %xmm1, %xmm10
        mulsd   .L7(%rip), %xmm10
        subsd   %xmm10, %xmm6
        movsd   %xmm2, %xmm10
        mulsd   .L11(%rip), %xmm10
        addsd   %xmm10, %xmm6
        divsd   .L6(%rip), %xmm6        /* cp1 */
        /* cp2 = (-s1+5*s2+2*s3)/6 */
        movsd   %xmm2, %xmm10
        mulsd   .L5(%rip), %xmm10
        subsd   %xmm1, %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .L2(%rip), %xmm11
        addsd   %xmm11, %xmm10
        divsd   .L6(%rip), %xmm10       /* cp2 */
        /* cp3 = (2*s2+5*s3-s4)/6 */
        movsd   %xmm2, %xmm11
        mulsd   .L2(%rip), %xmm11       /* 2*s2 */
        movsd   %xmm3, %xmm12
        mulsd   .L5(%rip), %xmm12       /* 5*s3 */
        addsd   %xmm12, %xmm11
        subsd   %xmm4, %xmm11
        divsd   .L6(%rip), %xmm11       /* cp3 */
        /* cm1 = (-s0+5*s1+2*s2)/6 */
        movsd   %xmm1, %xmm12
        mulsd   .L5(%rip), %xmm12       /* 5*s1 */
        subsd   %xmm0, %xmm12
        movsd   %xmm2, %xmm13
        mulsd   .L2(%rip), %xmm13       /* 2*s2 */
        addsd   %xmm13, %xmm12
        divsd   .L6(%rip), %xmm12       /* cm1 */
        /* cm2 = (2*s1+5*s2-s3)/6 */
        movsd   %xmm1, %xmm13
        mulsd   .L2(%rip), %xmm13       /* 2*s1 */
        movsd   %xmm2, %xmm14
        mulsd   .L5(%rip), %xmm14       /* 5*s2 */
        addsd   %xmm14, %xmm13
        subsd   %xmm3, %xmm13
        divsd   .L6(%rip), %xmm13       /* cm2 */
        /* cm3 = (11*s2-7*s3+2*s4)/6 */
        movsd   %xmm2, %xmm14
        mulsd   .L11(%rip), %xmm14      /* 11*s2 */
        movsd   %xmm3, %xmm5
        mulsd   .L7(%rip), %xmm5        /* 7*s3  */
        subsd   %xmm5, %xmm14
        movsd   %xmm4, %xmm5
        mulsd   .L2(%rip), %xmm5        /* 2*s4  */
        addsd   %xmm5, %xmm14
        divsd   .L6(%rip), %xmm14       /* cm3   */

        /* up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3  (0.1,0.6,0.3) */
        movsd   %xmm8, %xmm0
        mulsd   .L10(%rip), %xmm0       /* w1 = 0.1*b1 */
        movsd   %xmm7, %xmm1
        mulsd   .L60(%rip), %xmm1       /* w2 = 0.6*b2 */
        movsd   %xmm9, %xmm3
        mulsd   .L30(%rip), %xmm3       /* w3 = 0.3*b3 */
        movsd   %xmm0, %xmm4
        addsd   %xmm1, %xmm4
        addsd   %xmm3, %xmm4            /* sum */
        divsd   %xmm4, %xmm0
        mulsd   %xmm6, %xmm0
        divsd   %xmm4, %xmm1
        mulsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm4, %xmm3
        mulsd   %xmm11, %xmm3
        addsd   %xmm3, %xmm0            /* up */
        movsd   %xmm0, %xmm5            /* save up */

        /* um = w1/sum*cm1 + w2/sum*cm2 + w3/sum*cm3  (0.3,0.6,0.1) */
        movsd   %xmm8, %xmm0
        mulsd   .L30(%rip), %xmm0       /* w1 = 0.3*b1 */
        movsd   %xmm7, %xmm1
        mulsd   .L60(%rip), %xmm1       /* w2 = 0.6*b2 */
        movsd   %xmm9, %xmm3
        mulsd   .L10(%rip), %xmm3       /* w3 = 0.1*b3 */
        movsd   %xmm0, %xmm4
        addsd   %xmm1, %xmm4
        addsd   %xmm3, %xmm4            /* sum */
        divsd   %xmm4, %xmm0
        mulsd   %xmm12, %xmm0
        divsd   %xmm4, %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm4, %xmm3
        mulsd   %xmm14, %xmm3
        addsd   %xmm3, %xmm0            /* um */

        /* um' = f*um + (1-f)*s2 ; up' = f*up + (1-f)*s2 */
        movsd   %xmm15, %xmm1
        mulsd   %xmm0, %xmm1            /* f*um */
        movsd   .L1(%rip), %xmm3
        subsd   %xmm15, %xmm3           /* 1-f  */
        mulsd   %xmm2, %xmm3            /* (1-f)*s2 */
        addsd   %xmm3, %xmm1            /* um'  */
        movsd   %xmm15, %xmm3
        mulsd   %xmm5, %xmm3            /* f*up */
        movsd   .L1(%rip), %xmm4
        subsd   %xmm15, %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, %xmm3            /* up'  */

        /* if ((up-s2)*(s2-um) <= 0) um = up = s2 */
        movsd   %xmm3, %xmm0
        subsd   %xmm2, %xmm0            /* up - s2 */
        movsd   %xmm2, %xmm4
        subsd   %xmm1, %xmm4            /* s2 - um */
        mulsd   %xmm4, %xmm0
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm0            /* product ? 0 */
        ja      1f
        movsd   %xmm2, %xmm1
        movsd   %xmm2, %xmm3
1:      movsd   %xmm1, (%r9)            /* qm[v] */
        movsd   %xmm3, (%r8)            /* qp[v] */
        addq    $8, %r11
        addq    $8, %r9
        addq    $8, %r8
        decl    %ecx
        jnz     .Lrec_loop

        /* floors on density / pressure */
        movsd   448(%rsp), %xmm0        /* smalldens */
        movsd   64(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 64(%rsp)         /* qm[DENS] */
        movsd   128(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 128(%rsp)        /* qp[DENS] */
        movsd   456(%rsp), %xmm0        /* smallpres */
        movsd   96(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 96(%rsp)         /* qm[PRES] */
        movsd   160(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 160(%rsp)        /* qp[PRES] */

        /* ----------------------- flux for c >= 0 ---------------------- */
        testq   %r14, %r14
        js      .Lafter_flux

        imulq   $40, %r14, %rdx
        addq    %rbx, %rdx              /* F = flux + 5*c */

        /* hll = hybrid && (shock[c] || shock[c+1]) */
        xorl    %r11d, %r11d
        testq   %rbp, %rbp
        jz      2f
        movq    (%r13,%r14,8), %rax
        orq     8(%r13,%r14,8), %rax
        setne   %r11b
2:
        /* ---- riemann(prevp, qm, hll, tiny, F) ---- */
        movsd   0(%rsp), %xmm0
        minsd   64(%rsp), %xmm0
        movsd   32(%rsp), %xmm1
        minsd   96(%rsp), %xmm1
        minsd   %xmm1, %xmm0            /* m */
        movsd   440(%rsp), %xmm1        /* tiny */
        ucomisd %xmm1, %xmm0
        jb      .Lzflux

        movsd   40(%rsp), %xmm2         /* L[GAMC] */
        mulsd   32(%rsp), %xmm2         /* * L[PRES] */
        divsd   0(%rsp), %xmm2          /* / L[DENS] */
        sqrtsd  %xmm2, %xmm2            /* al */
        movsd   104(%rsp), %xmm3        /* R[GAMC] */
        mulsd   96(%rsp), %xmm3
        divsd   64(%rsp), %xmm3
        sqrtsd  %xmm3, %xmm3            /* ar */
        movsd   8(%rsp), %xmm4
        subsd   %xmm2, %xmm4
        movsd   72(%rsp), %xmm0
        subsd   %xmm3, %xmm0
        minsd   %xmm0, %xmm4            /* sl */
        movsd   8(%rsp), %xmm5
        addsd   %xmm2, %xmm5
        movsd   72(%rsp), %xmm0
        addsd   %xmm3, %xmm0
        maxsd   %xmm0, %xmm5            /* sr */

        /* cons(L, ul) */
        movsd   0(%rsp), %xmm6
        movsd   %xmm6, 192(%rsp)        /* ul[0] */
        movsd   %xmm6, %xmm7
        mulsd   8(%rsp), %xmm7
        movsd   %xmm7, 200(%rsp)        /* ul[1] */
        movsd   %xmm6, %xmm7
        mulsd   16(%rsp), %xmm7
        movsd   %xmm7, 208(%rsp)        /* ul[2] */
        movsd   %xmm6, %xmm7
        mulsd   24(%rsp), %xmm7
        movsd   %xmm7, 216(%rsp)        /* ul[3] */
        movsd   8(%rsp), %xmm7
        mulsd   %xmm7, %xmm7
        movsd   16(%rsp), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   24(%rsp), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7            /* sum */
        movsd   .L05(%rip), %xmm8
        mulsd   %xmm6, %xmm8            /* 0.5*d */
        mulsd   %xmm7, %xmm8
        addsd   48(%rsp), %xmm8         /* + RHOE */
        movsd   %xmm8, 224(%rsp)        /* ul[4] */

        /* cons(R, ur) */
        movsd   64(%rsp), %xmm6
        movsd   %xmm6, 232(%rsp)        /* ur[0] */
        movsd   %xmm6, %xmm7
        mulsd   72(%rsp), %xmm7
        movsd   %xmm7, 240(%rsp)        /* ur[1] */
        movsd   %xmm6, %xmm7
        mulsd   80(%rsp), %xmm7
        movsd   %xmm7, 248(%rsp)        /* ur[2] */
        movsd   %xmm6, %xmm7
        mulsd   88(%rsp), %xmm7
        movsd   %xmm7, 256(%rsp)        /* ur[3] */
        movsd   72(%rsp), %xmm7
        mulsd   %xmm7, %xmm7
        movsd   80(%rsp), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   88(%rsp), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .L05(%rip), %xmm8
        mulsd   %xmm6, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   112(%rsp), %xmm8        /* + RHOE */
        movsd   %xmm8, 264(%rsp)        /* ur[4] */

        /* phys(L, ul, fl) */
        movsd   8(%rsp), %xmm6          /* un */
        movsd   192(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        movsd   %xmm7, 272(%rsp)        /* fl[0] */
        movsd   200(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        addsd   32(%rsp), %xmm7         /* + L[PRES] */
        movsd   %xmm7, 280(%rsp)        /* fl[1] */
        movsd   208(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        movsd   %xmm7, 288(%rsp)        /* fl[2] */
        movsd   216(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        movsd   %xmm7, 296(%rsp)        /* fl[3] */
        movsd   224(%rsp), %xmm7
        addsd   32(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        movsd   %xmm7, 304(%rsp)        /* fl[4] */

        /* phys(R, ur, fr) */
        movsd   72(%rsp), %xmm6         /* un */
        movsd   232(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        movsd   %xmm7, 312(%rsp)        /* fr[0] */
        movsd   240(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        addsd   96(%rsp), %xmm7         /* + R[PRES] */
        movsd   %xmm7, 320(%rsp)        /* fr[1] */
        movsd   248(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        movsd   %xmm7, 328(%rsp)        /* fr[2] */
        movsd   256(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        movsd   %xmm7, 336(%rsp)        /* fr[3] */
        movsd   264(%rsp), %xmm7
        addsd   96(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        movsd   %xmm7, 344(%rsp)        /* fr[4] */

        /* -------------------- wave selection ----------------------- */
        testl   %r11d, %r11d
        jnz     .Lhll

        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm4            /* sl ? 0 */
        jae     .Lcopy_fl               /* sl >= 0 */
        ucomisd %xmm0, %xmm5            /* sr ? 0 */
        jb      .Lcopy_fr               /* sr <  0 */
        jmp     .Ltwo_wave

.Lhll:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm4            /* sl ? 0 */
        ja      .Lcopy_fl               /* sl >  0 */
        ucomisd %xmm0, %xmm5            /* sr ? 0 */
        jb      .Lcopy_fr               /* sr <  0 */
        /* hll mixture */
        movsd   %xmm5, %xmm0
        subsd   %xmm4, %xmm0            /* sr - sl */
        movsd   %xmm5, %xmm1
        mulsd   %xmm4, %xmm1            /* sr * sl */
        xorl    %ecx, %ecx
.Lhllmix:
        movsd   272(%rsp,%rcx,8), %xmm2 /* fl[v] */
        mulsd   %xmm5, %xmm2            /* sr*fl */
        movsd   312(%rsp,%rcx,8), %xmm3 /* fr[v] */
        mulsd   %xmm4, %xmm3            /* sl*fr */
        subsd   %xmm3, %xmm2
        movsd   232(%rsp,%rcx,8), %xmm3 /* ur[v] */
        subsd   192(%rsp,%rcx,8), %xmm3 /* - ul[v] */
        mulsd   %xmm1, %xmm3
        addsd   %xmm3, %xmm2
        divsd   %xmm0, %xmm2
        movsd   %xmm2, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lhllmix
        jmp     .Lriem_done

.Lcopy_fl:
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 0(%rdx)
        movsd   280(%rsp), %xmm0
        movsd   %xmm0, 8(%rdx)
        movsd   288(%rsp), %xmm0
        movsd   %xmm0, 16(%rdx)
        movsd   296(%rsp), %xmm0
        movsd   %xmm0, 24(%rdx)
        movsd   304(%rsp), %xmm0
        movsd   %xmm0, 32(%rdx)
        jmp     .Lriem_done

.Lcopy_fr:
        movsd   312(%rsp), %xmm0
        movsd   %xmm0, 0(%rdx)
        movsd   320(%rsp), %xmm0
        movsd   %xmm0, 8(%rdx)
        movsd   328(%rsp), %xmm0
        movsd   %xmm0, 16(%rdx)
        movsd   336(%rsp), %xmm0
        movsd   %xmm0, 24(%rdx)
        movsd   344(%rsp), %xmm0
        movsd   %xmm0, 32(%rdx)
        jmp     .Lriem_done

.Lzflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rdx)
        movsd   %xmm0, 8(%rdx)
        movsd   %xmm0, 16(%rdx)
        movsd   %xmm0, 24(%rdx)
        movsd   %xmm0, 32(%rdx)
        jmp     .Lriem_done

        /* ------------- two-wave (non-hll) solution ---------------- */
.Ltwo_wave:
        /* lm = L[DENS]*(sl - L[VELX]) */
        movsd   %xmm4, %xmm0
        subsd   8(%rsp), %xmm0
        mulsd   0(%rsp), %xmm0
        /* rm = R[DENS]*(sr - R[VELX]) */
        movsd   %xmm5, %xmm1
        subsd   72(%rsp), %xmm1
        mulsd   64(%rsp), %xmm1
        /* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES])/(rm-lm) */
        movsd   %xmm1, %xmm2
        mulsd   72(%rsp), %xmm2         /* rm*Rv */
        movsd   %xmm0, %xmm3
        mulsd   8(%rsp), %xmm3          /* lm*Lv */
        subsd   %xmm3, %xmm2
        addsd   32(%rsp), %xmm2
        subsd   96(%rsp), %xmm2
        movsd   %xmm1, %xmm3
        subsd   %xmm0, %xmm3            /* rm - lm */
        divsd   %xmm3, %xmm2            /* contact */
        /* pstar = lm*(contact - L[VELX]) + L[PRES] */
        movsd   %xmm2, %xmm3
        subsd   8(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        addsd   32(%rsp), %xmm3         /* pstar */
        /* choose side */
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm2            /* contact ? 0 */
        jae     .LstarL
        leaq    64(%rsp), %rax          /* q = R              */
        leaq    232(%rsp), %rcx         /* u = ur             */
        leaq    312(%rsp), %rdi         /* f = fr             */
        movsd   %xmm5, %xmm6            /* bound = sr         */
        jmp     .Lstar
.LstarL:
        leaq    0(%rsp), %rax           /* q = L              */
        leaq    192(%rsp), %rcx         /* u = ul             */
        leaq    272(%rsp), %rdi         /* f = fl             */
        movsd   %xmm4, %xmm6            /* bound = sl         */
.Lstar:
        movsd   %xmm6, %xmm0
        subsd   8(%rax), %xmm0          /* numer */
        movsd   %xmm6, %xmm1
        subsd   %xmm2, %xmm1            /* denom */
        movsd   0(%rax), %xmm7
        mulsd   %xmm0, %xmm7
        divsd   %xmm1, %xmm7            /* us[0] */
        movsd   %xmm7, %xmm8
        mulsd   %xmm2, %xmm8            /* us[1] = us[0]*contact */
        movsd   16(%rcx), %xmm9
        mulsd   %xmm0, %xmm9
        divsd   %xmm1, %xmm9            /* us[2] */
        movsd   24(%rcx), %xmm10
        mulsd   %xmm0, %xmm10
        divsd   %xmm1, %xmm10           /* us[3] */
        movsd   32(%rcx), %xmm11
        mulsd   %xmm0, %xmm11           /* u[4]*numer */
        movsd   %xmm3, %xmm12
        mulsd   %xmm2, %xmm12           /* pstar*contact */
        addsd   %xmm12, %xmm11
        movsd   32(%rax), %xmm12
        mulsd   8(%rax), %xmm12         /* q[PRES]*q[VELX] */
        subsd   %xmm12, %xmm11
        divsd   %xmm1, %xmm11           /* us[4] */
        /* F[v] = f[v] + bound*(us[v] - u[v]) */
        movsd   %xmm7, %xmm12
        subsd   0(%rcx), %xmm12
        mulsd   %xmm6, %xmm12
        addsd   0(%rdi), %xmm12
        movsd   %xmm12, 0(%rdx)
        movsd   %xmm8, %xmm12
        subsd   8(%rcx), %xmm12
        mulsd   %xmm6, %xmm12
        addsd   8(%rdi), %xmm12
        movsd   %xmm12, 8(%rdx)
        movsd   %xmm9, %xmm12
        subsd   16(%rcx), %xmm12
        mulsd   %xmm6, %xmm12
        addsd   16(%rdi), %xmm12
        movsd   %xmm12, 16(%rdx)
        movsd   %xmm10, %xmm12
        subsd   24(%rcx), %xmm12
        mulsd   %xmm6, %xmm12
        addsd   24(%rdi), %xmm12
        movsd   %xmm12, 24(%rdx)
        movsd   %xmm11, %xmm12
        subsd   32(%rcx), %xmm12
        mulsd   %xmm6, %xmm12
        addsd   32(%rdi), %xmm12
        movsd   %xmm12, 32(%rdx)

        /* ------------------------ artificial viscosity -------------------- */
.Lriem_done:
        movsd   464(%rsp), %xmm0        /* cvisc */
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        je      .Lafter_flux

        imulq   $56, %r14, %r10
        leaq    168(%r12,%r10), %r10    /* &Q(c,0) */
        /* d = a[VELX] - b[VELX];  a = Q(c-1), b = Q(c) */
        movsd   -48(%r10), %xmm1
        subsd   8(%r10), %xmm1
        xorpd   %xmm2, %xmm2
        maxsd   %xmm2, %xmm1            /* max(d, 0) */
        mulsd   %xmm0, %xmm1            /* nu */

        /* ua = cons(a) */
        movsd   -56(%r10), %xmm2
        movsd   %xmm2, 352(%rsp)
        movsd   %xmm2, %xmm3
        mulsd   -48(%r10), %xmm3
        movsd   %xmm3, 360(%rsp)
        movsd   %xmm2, %xmm3
        mulsd   -40(%r10), %xmm3
        movsd   %xmm3, 368(%rsp)
        movsd   %xmm2, %xmm3
        mulsd   -32(%r10), %xmm3
        movsd   %xmm3, 376(%rsp)
        movsd   -48(%r10), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   -40(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   -32(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   .L05(%rip), %xmm4
        mulsd   %xmm2, %xmm4
        mulsd   %xmm3, %xmm4
        addsd   -8(%r10), %xmm4
        movsd   %xmm4, 384(%rsp)

        /* ub = cons(b) */
        movsd   0(%r10), %xmm2
        movsd   %xmm2, 392(%rsp)
        movsd   %xmm2, %xmm3
        mulsd   8(%r10), %xmm3
        movsd   %xmm3, 400(%rsp)
        movsd   %xmm2, %xmm3
        mulsd   16(%r10), %xmm3
        movsd   %xmm3, 408(%rsp)
        movsd   %xmm2, %xmm3
        mulsd   24(%r10), %xmm3
        movsd   %xmm3, 416(%rsp)
        movsd   8(%r10), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   .L05(%rip), %xmm4
        mulsd   %xmm2, %xmm4
        mulsd   %xmm3, %xmm4
        addsd   48(%r10), %xmm4
        movsd   %xmm4, 424(%rsp)

        /* F[v] += nu * (ua[v] - ub[v]) */
        xorl    %ecx, %ecx
.Lcvisc:
        movsd   352(%rsp,%rcx,8), %xmm0
        subsd   392(%rsp,%rcx,8), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   (%rdx,%rcx,8), %xmm2
        addsd   %xmm0, %xmm2
        movsd   %xmm2, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lcvisc

        /* -------------------- next cell ---------------------------- */
.Lafter_flux:
        movups  128(%rsp), %xmm0
        movups  144(%rsp), %xmm1
        movups  160(%rsp), %xmm2
        movsd   176(%rsp), %xmm3
        movups  %xmm0, 0(%rsp)          /* prevp = qp */
        movups  %xmm1, 16(%rsp)
        movups  %xmm2, 32(%rsp)
        movsd   %xmm3, 48(%rsp)

        incq    %r14
        cmpq    %r15, %r14
        jle     .Lloop

        addq    $512, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .balign 16
.Labs:   .quad  0x7fffffffffffffff, 0x7fffffffffffffff
.Lzero:  .double 0.0
.L1:     .double 1.0
.L2:     .double 2.0
.L3:     .double 3.0
.L4:     .double 4.0
.L5:     .double 5.0
.L6:     .double 6.0
.L7:     .double 7.0
.L11:    .double 11.0
.L025:   .double 0.25
.L05:    .double 0.5
.L50:    .double 0.5
.L75:    .double 0.75
.L10:    .double 0.1
.L30:    .double 0.3
.L60:    .double 0.6
.L85:    .double 0.85
.L1312:  .double 1.0833333333333333
.L1e36:  .double 1e-36
.L1e99:  .double 1e-99

        .section .note.GNU-stack,"",@progbits
