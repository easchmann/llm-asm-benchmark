/*
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * System V AMD64, GNU as, AT&T syntax.
 * Stack layout (after the prologue):
 *   rsp+0    prevp[7]     (previous qp)
 *   rsp+56   qm[7]        (right state of the left cell)
 *   rsp+112  qp[7]        (left state of the right cell)
 *   rsp+168  b1,b2,b3 / us[0..4]
 *   rsp+216  sl
 *   rsp+224  sr
 *   rsp+232  ul[5]
 *   rsp+280  ur[5]
 *   rsp+320  fl[5]
 *   rsp+368  fr[5]
 *   rsp+416  (free, used by viscosity bookkeeping)
 * Registers kept for the whole loop:
 *   r12 = n, r13 = &Q(c,0), r14 = shock, r15 = flux, rbp = c, rbx = hybrid
 *   xmm12 = tiny, xmm13 = smalldens, xmm14 = smallpres, xmm15 = cvisc
 *   xmm11 = flattening factor, xmm10 = 1.0 - fact
 */

    .text
    .p2align 4
    .globl  ni_faceflux
    .type   ni_faceflux, @function
ni_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $512, %rsp

    movq    %rdi, %r12              /* n                        */
    movq    %rsi, %r13              /* q                        */
    movq    %rdx, %r14              /* shock                    */
    movq    %rcx, %rbx              /* hybrid                   */
    movq    %r8,  %r15              /* flux                     */
    movapd  %xmm0, %xmm12           /* tiny                     */
    movapd  %xmm1, %xmm13           /* smalldens                */
    movapd  %xmm2, %xmm14           /* smallpres                */
    movapd  %xmm3, %xmm15           /* cvisc                    */

    movq    $-1, %rbp               /* c = -1                   */
    leaq    112(%r13), %r13         /* r13 = &Q(-1,0) = q+112   */

    .p2align 4
.Lloop:
    /* ---------------- flattening(q, c) ---------------- */
    movsd   88(%r13), %xmm0         /* Q(c+1,PRES)              */
    subsd   -24(%r13), %xmm0        /* - Q(c-1,PRES)            */
    andpd   .Labs(%rip), %xmm0      /* dp                       */
    movsd   144(%r13), %xmm1        /* Q(c+2,PRES)              */
    subsd   -80(%r13), %xmm1        /* - Q(c-2,PRES)            */
    andpd   .Labs(%rip), %xmm1      /* dp2                      */
    movapd  %xmm1, %xmm2
    maxsd   .Lc1e99(%rip), %xmm2    /* den = dp2 > 1e-99 ? ...  */
    movapd  %xmm0, %xmm3
    divsd   %xmm2, %xmm3            /* b                        */
    movsd   40(%r13), %xmm2         /* Q(c,GAMC)                */
    mulsd   32(%r13), %xmm2         /* * Q(c,PRES)              */
    movapd  %xmm0, %xmm4
    divsd   %xmm2, %xmm4            /* z                        */
    movsd   .Lc085(%rip), %xmm5
    subsd   %xmm3, %xmm5
    divsd   .Lc010(%rip), %xmm5
    minsd   .Lc1(%rip), %xmm5
    maxsd   .Lc0(%rip), %xmm5       /* a = clamp((0.85-b)/0.10) */
    movsd   .Lc1(%rip), %xmm11      /* f = 1.0                  */
    movsd   64(%r13), %xmm0         /* Q(c+1,VELX)              */
    ucomisd 8(%r13), %xmm0          /* vs Q(c,VELX)             */
    jb      .Lconv
    jmp     .Lf_done
.Lconv:
    movsd   .Lc075(%rip), %xmm0
    subsd   %xmm4, %xmm0
    divsd   .Lc050(%rip), %xmm0
    minsd   .Lc1(%rip), %xmm0
    maxsd   .Lc0(%rip), %xmm0       /* fz = clamp((0.75-z)/0.50)*/
    movapd  %xmm5, %xmm11
    maxsd   %xmm0, %xmm11           /* f = a > fz ? a : fz      */
.Lf_done:
    minsd   .Lc1(%rip), %xmm11      /* f < 1.0 ? f : 1.0        */
    movsd   .Lc1(%rip), %xmm9
    subsd   %xmm11, %xmm9           /* 1.0 - f  (unused alias)  */
    movsd   .Lc1(%rip), %xmm10
    subsd   %xmm11, %xmm10          /* xmm10 = 1.0 - f          */

    /* ---------------- reconstruct(q, c, f) ---------------- */
    movq    %r13, %r10
    xorl    %ecx, %ecx              /* v = 0 */
.Lvloop:
    movsd   -112(%r10), %xmm0       /* s0 = Q(c-2,v) */
    movsd   -56(%r10),  %xmm1       /* s1 */
    movsd   0(%r10),    %xmm2       /* s2 */
    movsd   56(%r10),   %xmm3       /* s3 */
    movsd   112(%r10),  %xmm4       /* s4 */

    /* ---- b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 ---- */
    movsd   224(%rsp), %xmm5        /* (dummy, overwritten) */
    movsd   .Lc2(%rip), %xmm5
    mulsd   %xmm1, %xmm5            /* 2*s1 */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6            /* t */
    movsd   .Lc4(%rip), %xmm5
    mulsd   %xmm1, %xmm5            /* 4*s1 */
    movapd  %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    movsd   .Lc3(%rip), %xmm5
    mulsd   %xmm2, %xmm5            /* 3*s2 */
    addsd   %xmm5, %xmm7            /* u */
    movapd  %xmm6, %xmm5
    mulsd   %xmm6, %xmm5
    mulsd   .Lc1312(%rip), %xmm5
    movapd  %xmm7, %xmm6
    mulsd   %xmm7, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* b1 */
    movsd   %xmm5, 168(%rsp)

    /* ---- b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 ---- */
    movsd   .Lc2(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6            /* t */
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7            /* u */
    movapd  %xmm6, %xmm5
    mulsd   %xmm6, %xmm5
    mulsd   .Lc1312(%rip), %xmm5
    movapd  %xmm7, %xmm6
    mulsd   %xmm7, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* b2 */
    movsd   %xmm5, 176(%rsp)

    /* ---- b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 ---- */
    movsd   .Lc2(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6           /* t */
    movsd   .Lc3(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    movsd   .Lc4(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7           /* u */
    movapd  %xmm6, %xmm5
    mulsd   %xmm6, %xmm5
    mulsd   .Lc1312(%rip), %xmm5
    movapd  %xmm7, %xmm6
    mulsd   %xmm7, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5           /* b3 */
    movsd   %xmm5, 184(%rsp)

    /* ---- tau = |b1-b3| ; bi = 1 + tau/(bi+1e-36) ---- */
    movsd   168(%rsp), %xmm5
    movsd   184(%rsp), %xmm6
    movapd  %xmm5, %xmm7
    subsd   %xmm6, %xmm7
    andpd   .Labs(%rip), %xmm7     /* tau */
    movsd   168(%rsp), %xmm5
    addsd   .Lc1e36(%rip), %xmm5
    movapd  %xmm7, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lc1(%rip), %xmm6
    movsd   %xmm6, 168(%rsp)
    movsd   176(%rsp), %xmm5
    addsd   .Lc1e36(%rip), %xmm5
    movapd  %xmm7, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lc1(%rip), %xmm6
    movsd   %xmm6, 176(%rsp)
    movsd   184(%rsp), %xmm5
    addsd   .Lc1e36(%rip), %xmm5
    movapd  %xmm7, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lc1(%rip), %xmm6
    movsd   %xmm6, 184(%rsp)

    /* ---- cp1,cp2,cp3 ---- */
    movsd   .Lc2(%rip), %xmm5
    mulsd   %xmm0, %xmm5            /* 2*s0 */
    movsd   .Lc7(%rip), %xmm6
    mulsd   %xmm1, %xmm6            /* 7*s1 */
    subsd   %xmm6, %xmm5
    movsd   .Lc11(%rip), %xmm6
    mulsd   %xmm2, %xmm6            /* 11*s2 */
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, 192(%rsp)        /* cp1 */

    movapd  %xmm1, %xmm5
    xorpd   .Lneg(%rip), %xmm5      /* -s1 */
    movsd   .Lc5(%rip), %xmm6
    mulsd   %xmm2, %xmm6            /* 5*s2 */
    addsd   %xmm6, %xmm5
    movsd   .Lc2(%rip), %xmm6
    mulsd   %xmm3, %xmm6            /* 2*s3 */
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, 200(%rsp)        /* cp2 */

    movsd   .Lc2(%rip), %xmm5
    mulsd   %xmm2, %xmm5            /* 2*s2 */
    movsd   .Lc5(%rip), %xmm6
    mulsd   %xmm3, %xmm6            /* 5*s3 */
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   .Lc6(%rip), %xmm5
    movsd   %xmm5, 208(%rsp)        /* cp3 */

    /* ---- cm1,cm2,cm3 (kept in xmm5,xmm6,xmm7) ---- */
    movapd  %xmm0, %xmm5
    xorpd   .Lneg(%rip), %xmm5      /* -s0 */
    movsd   .Lc5(%rip), %xmm6
    mulsd   %xmm1, %xmm6            /* 5*s1 */
    addsd   %xmm6, %xmm5
    movsd   .Lc2(%rip), %xmm6
    mulsd   %xmm2, %xmm6            /* 2*s2 */
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5       /* cm1 */

    movsd   .Lc2(%rip), %xmm6
    mulsd   %xmm1, %xmm6            /* 2*s1 */
    movsd   .Lc5(%rip), %xmm7
    mulsd   %xmm2, %xmm7            /* 5*s2 */
    addsd   %xmm7, %xmm6
    subsd   %xmm3, %xmm6
    divsd   .Lc6(%rip), %xmm6       /* cm2 */

    movsd   .Lc11(%rip), %xmm7
    mulsd   %xmm2, %xmm7            /* 11*s2 */
    movsd   .Lc7(%rip), %xmm8
    mulsd   %xmm3, %xmm8            /* 7*s3 */
    subsd   %xmm8, %xmm7
    movsd   .Lc2(%rip), %xmm8
    mulsd   %xmm4, %xmm8            /* 2*s4 */
    addsd   %xmm8, %xmm7
    divsd   .Lc6(%rip), %xmm7       /* cm3 */

    /* ---- up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3 ---- */
    movsd   168(%rsp), %xmm0
    mulsd   .Lcw01(%rip), %xmm0     /* w1 */
    movsd   176(%rsp), %xmm1
    mulsd   .Lcw06(%rip), %xmm1     /* w2 */
    movsd   184(%rsp), %xmm2
    mulsd   .Lcw03(%rip), %xmm2     /* w3 */
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3            /* sum */
    divsd   %xmm3, %xmm0
    mulsd   192(%rsp), %xmm0
    divsd   %xmm3, %xmm1
    mulsd   200(%rsp), %xmm1
    divsd   %xmm3, %xmm2
    mulsd   208(%rsp), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0            /* up */
    movapd  %xmm0, %xmm8            /* save up */

    /* ---- um = w1/sum*cm1 + w2/sum*cm2 + w3/sum*cm3 ---- */
    movsd   168(%rsp), %xmm0
    mulsd   .Lcw03(%rip), %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   .Lcw06(%rip), %xmm1
    movsd   184(%rsp), %xmm2
    mulsd   .Lcw01(%rip), %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm3, %xmm0
    mulsd   %xmm5, %xmm0            /* cm1 */
    divsd   %xmm3, %xmm1
    mulsd   %xmm6, %xmm1            /* cm2 */
    divsd   %xmm3, %xmm2
    mulsd   %xmm7, %xmm2            /* cm3 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0            /* um */

    /* ---- flattening blend + monotonic clamp ---- */
    movsd   0(%r10), %xmm4          /* s2 */
    mulsd   %xmm11, %xmm0           /* f*um */
    movapd  %xmm10, %xmm3
    mulsd   %xmm4, %xmm3            /* (1-f)*s2 */
    addsd   %xmm3, %xmm0            /* um */
    movsd   %xmm0, %xmm3            /* save um */
    mulsd   %xmm11, %xmm8           /* f*up */
    movapd  %xmm10, %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm8            /* up */

    movapd  %xmm8, %xmm1
    subsd   %xmm4, %xmm1            /* up - s2 */
    movapd  %xmm4, %xmm2
    subsd   %xmm3, %xmm2            /* s2 - um */
    mulsd   %xmm2, %xmm1            /* pr */
    ucomisd .Lc0(%rip), %xmm1
    jp      .Lno_clamp
    jbe     .Lclamp_set
.Lno_clamp:
    movsd   %xmm3, 56(%rsp,%rcx,8)  /* qm[v] = um */
    movsd   %xmm8, 112(%rsp,%rcx,8) /* qp[v] = up */
    jmp     .Lv_next
.Lclamp_set:
    movsd   %xmm4, 56(%rsp,%rcx,8)
    movsd   %xmm4, 112(%rsp,%rcx,8)
.Lv_next:
    addq    $8, %r10
    addl    $1, %ecx
    cmpl    $7, %ecx
    jl      .Lvloop

    /* ---- limits on the reconstructed states ---- */
    movsd   56(%rsp), %xmm0
    maxsd   %xmm13, %xmm0           /* qm[DENS] */
    movsd   %xmm0, 56(%rsp)
    movsd   88(%rsp), %xmm0
    maxsd   %xmm14, %xmm0           /* qm[PRES] */
    movsd   %xmm0, 88(%rsp)
    movsd   112(%rsp), %xmm0
    maxsd   %xmm13, %xmm0           /* qp[DENS] */
    movsd   %xmm0, 112(%rsp)
    movsd   144(%rsp), %xmm0
    maxsd   %xmm14, %xmm0           /* qp[PRES] */
    movsd   %xmm0, 144(%rsp)

    /* ---------------- flux through face c (c >= 0) ---------------- */
    testq   %rbp, %rbp
    js      .Lnovisc

    imulq   $40, %rbp, %r9
    addq    %r15, %r9               /* F = flux + 5*c */

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    xorl    %ecx, %ecx
    testq   %rbx, %rbx
    je      .Lhll_ready
    movq    (%r14,%rbp,8), %rax
    orq     8(%r14,%rbp,8), %rax
    setne   %cl
.Lhll_ready:

    /* m = min(L[DENS],R[DENS],L[PRES],R[PRES]);  if (m < tiny) F = 0 */
    movsd   0(%rsp), %xmm0
    minsd   32(%rsp), %xmm0
    minsd   56(%rsp), %xmm0
    minsd   88(%rsp), %xmm0
    ucomisd %xmm12, %xmm0
    jp      .Lri_ok
    jae     .Lri_ok
    xorpd   %xmm0, %xmm0
    movups  %xmm0, 0(%r9)
    movsd   %xmm0, 32(%r9)
    jmp     .Lflux_done
.Lri_ok:
    /* al, ar */
    movsd   40(%rsp), %xmm4         /* L[GAMC] */
    mulsd   32(%rsp), %xmm4
    divsd   0(%rsp), %xmm4
    sqrtsd  %xmm4, %xmm4            /* al */
    movsd   96(%rsp), %xmm5         /* R[GAMC] */
    mulsd   88(%rsp), %xmm5
    divsd   56(%rsp), %xmm5
    sqrtsd  %xmm5, %xmm5            /* ar */
    /* sl = min(L[VELX]-al, R[VELX]-ar) */
    movsd   8(%rsp), %xmm6
    subsd   %xmm4, %xmm6
    movsd   64(%rsp), %xmm7
    subsd   %xmm5, %xmm7
    movapd  %xmm6, %xmm8
    minsd   %xmm7, %xmm8
    movsd   %xmm8, 216(%rsp)        /* sl */
    /* sr = max(L[VELX]+al, R[VELX]+ar) */
    movsd   8(%rsp), %xmm6
    addsd   %xmm4, %xmm6
    movsd   64(%rsp), %xmm7
    addsd   %xmm5, %xmm7
    movapd  %xmm6, %xmm8
    maxsd   %xmm7, %xmm8
    movsd   %xmm8, 224(%rsp)        /* sr */

    /* ---- ul = cons(L), fl = phys(L,ul) ---- */
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)        /* ul[0] */
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)        /* ul[1] */
    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)        /* ul[2] */
    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)        /* ul[3] */
    movsd   8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc05(%rip), %xmm1
    mulsd   0(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%rsp), %xmm1
    movsd   %xmm1, 264(%rsp)        /* ul[4] */
    movsd   232(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)        /* fl[0] */
    movsd   240(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    addsd   32(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)        /* fl[1] */
    movsd   248(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)        /* fl[2] */
    movsd   256(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)        /* fl[3] */
    movsd   264(%rsp), %xmm0
    addsd   32(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 352(%rsp)        /* fl[4] */

    /* ---- ur = cons(R), fr = phys(R,ur) ---- */
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)        /* ur[0] */
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)        /* ur[1] */
    movsd   56(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)        /* ur[2] */
    movsd   56(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)        /* ur[3] */
    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc05(%rip), %xmm1
    mulsd   56(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   104(%rsp), %xmm1
    movsd   %xmm1, 312(%rsp)        /* ur[4] */
    movsd   280(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)        /* fr[0] */
    movsd   288(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    addsd   88(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)        /* fr[1] */
    movsd   296(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)        /* fr[2] */
    movsd   304(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)        /* fr[3] */
    movsd   312(%rsp), %xmm0
    addsd   88(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 400(%rsp)        /* fr[4] */

    testl   %ecx, %ecx
    jne     .Lhll

    /* ---------------- non-HLL: Rusanov/HLLC ---------------- */
    movsd   216(%rsp), %xmm0        /* sl */
    ucomisd .Lc0(%rip), %xmm0
    jae     .Luse_fl                /* sl >= 0 */
    movsd   224(%rsp), %xmm0        /* sr */
    ucomisd .Lc0(%rip), %xmm0
    jb      .Luse_fr                /* sr < 0 */

    /* lm, rm, contact, pstar */
    movsd   216(%rsp), %xmm0
    subsd   8(%rsp), %xmm0          /* sl - L[VELX] */
    mulsd   0(%rsp), %xmm0          /* lm */
    movsd   224(%rsp), %xmm1
    subsd   64(%rsp), %xmm1         /* sr - R[VELX] */
    mulsd   56(%rsp), %xmm1         /* rm */
    movapd  %xmm1, %xmm2
    mulsd   64(%rsp), %xmm2         /* rm*R[VELX] */
    movapd  %xmm0, %xmm3
    mulsd   8(%rsp), %xmm3          /* lm*L[VELX] */
    subsd   %xmm3, %xmm2
    addsd   32(%rsp), %xmm2
    subsd   88(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3            /* rm - lm */
    divsd   %xmm3, %xmm2            /* contact */
    movapd  %xmm2, %xmm4
    subsd   8(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   32(%rsp), %xmm4         /* pstar */

    ucomisd .Lc0(%rip), %xmm2       /* contact >= 0 ? */
    jae     .Lstar_L
    /* star around R */
    leaq    56(%rsp), %rsi          /* R base */
    leaq    280(%rsp), %r10         /* ur */
    leaq    368(%rsp), %rdi         /* fr */
    movsd   224(%rsp), %xmm5        /* bound = sr */
    jmp     .Lstar_common
.Lstar_L:
    /* star around L */
    leaq    (%rsp), %rsi            /* L base */
    leaq    232(%rsp), %r10         /* ul */
    leaq    320(%rsp), %rdi         /* fl */
    movsd   216(%rsp), %xmm5        /* bound = sl */
.Lstar_common:
    movapd  %xmm5, %xmm6
    subsd   %xmm2, %xmm6            /* denom = bound - contact */
    movapd  %xmm5, %xmm7
    subsd   8(%rsi), %xmm7          /* numer = bound - q[VELX] */
    /* us[0] = q[DENS]*numer/denom */
    movsd   (%rsi), %xmm0
    mulsd   %xmm7, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 168(%rsp)
    /* us[1] = us[0]*contact */
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 176(%rsp)
    /* us[2], us[3] */
    movsd   16(%r10), %xmm0
    mulsd   %xmm7, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   24(%r10), %xmm0
    mulsd   %xmm7, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 192(%rsp)
    /* us[4] */
    movsd   32(%r10), %xmm0
    mulsd   %xmm7, %xmm0
    movapd  %xmm4, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsi), %xmm1
    mulsd   8(%rsi), %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 200(%rsp)
    /* F[v] = f[v] + bound*(us[v]-u[v]) */
    movsd   168(%rsp), %xmm0
    subsd   0(%r10), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   0(%rdi), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   176(%rsp), %xmm0
    subsd   8(%r10), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   8(%rdi), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   184(%rsp), %xmm0
    subsd   16(%r10), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   16(%rdi), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   192(%rsp), %xmm0
    subsd   24(%r10), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   24(%rdi), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   200(%rsp), %xmm0
    subsd   32(%r10), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   32(%rdi), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lflux_done

    /* ---------------- HLL ---------------- */
.Lhll:
    movsd   216(%rsp), %xmm0        /* sl */
    ucomisd .Lc0(%rip), %xmm0
    ja      .Luse_fl                /* sl > 0 */
    movsd   224(%rsp), %xmm0        /* sr */
    ucomisd .Lc0(%rip), %xmm0
    jb      .Luse_fr                /* sr < 0 */
    movsd   216(%rsp), %xmm0        /* sl */
    movsd   224(%rsp), %xmm1        /* sr */
    movapd  %xmm1, %xmm2
    mulsd   %xmm0, %xmm2            /* sr*sl */
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3            /* sr - sl */
    xorq    %rdx, %rdx
.Lhll_loop:
    movsd   320(%rsp,%rdx), %xmm4
    mulsd   %xmm1, %xmm4            /* sr*fl[v] */
    movsd   368(%rsp,%rdx), %xmm5
    mulsd   %xmm0, %xmm5            /* sl*fr[v] */
    subsd   %xmm5, %xmm4
    movsd   280(%rsp,%rdx), %xmm5
    subsd   232(%rsp,%rdx), %xmm5   /* ur[v] - ul[v] */
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, (%r9,%rdx)
    addq    $8, %rdx
    cmpq    $40, %rdx
    jb      .Lhll_loop
    jmp     .Lflux_done

    /* copy fl / fr into F */
.Luse_fl:
    movups  320(%rsp), %xmm0
    movups  %xmm0, 0(%r9)
    movups  336(%rsp), %xmm1
    movups  %xmm1, 16(%r9)
    movsd   352(%rsp), %xmm2
    movsd   %xmm2, 32(%r9)
    jmp     .Lflux_done
.Luse_fr:
    movups  368(%rsp), %xmm0
    movups  %xmm0, 0(%r9)
    movups  384(%rsp), %xmm1
    movups  %xmm1, 16(%r9)
    movsd   400(%rsp), %xmm2
    movsd   %xmm2, 32(%r9)

    /* ---------------- artificial viscosity ---------------- */
.Lflux_done:
    ucomisd .Lc0(%rip), %xmm15
    jp      .Ldo_visc
    jne     .Ldo_visc
    jmp     .Lnovisc
.Ldo_visc:
    /* d = a[VELX] - b[VELX] , nu = cvisc*max(d,0) */
    movsd   -48(%r13), %xmm0
    subsd   8(%r13), %xmm0
    maxsd   .Lc0(%rip), %xmm0
    mulsd   %xmm15, %xmm0           /* nu */
    /* v = 0 */
    movsd   -56(%r13), %xmm1
    subsd   0(%r13), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 0(%r9)
    /* v = 1 */
    movsd   -56(%r13), %xmm1
    mulsd   -48(%r13), %xmm1
    movsd   0(%r13), %xmm2
    mulsd   8(%r13), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 8(%r9)
    /* v = 2 */
    movsd   -56(%r13), %xmm1
    mulsd   -40(%r13), %xmm1
    movsd   0(%r13), %xmm2
    mulsd   16(%r13), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 16(%r9)
    /* v = 3 */
    movsd   -56(%r13), %xmm1
    mulsd   -32(%r13), %xmm1
    movsd   0(%r13), %xmm2
    mulsd   24(%r13), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 24(%r9)
    /* v = 4 */
    movsd   -48(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   -40(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -32(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   .Lc05(%rip), %xmm2
    mulsd   -56(%r13), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -8(%r13), %xmm2         /* ua[4] */
    movsd   8(%r13), %xmm3
    mulsd   %xmm3, %xmm3
    movsd   16(%r13), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   24(%r13), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   .Lc05(%rip), %xmm4
    mulsd   0(%r13), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   48(%r13), %xmm4         /* ub[4] */
    subsd   %xmm4, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, 32(%r9)

    /* ---------------- qp (of cell c) is prevp of cell c+1 ------- */
.Lnovisc:
    movups  112(%rsp), %xmm0
    movups  %xmm0, 0(%rsp)
    movups  128(%rsp), %xmm1
    movups  %xmm1, 16(%rsp)
    movups  144(%rsp), %xmm2
    movups  %xmm2, 32(%rsp)
    movsd   160(%rsp), %xmm3
    movsd   %xmm3, 48(%rsp)

    addq    $56, %r13
    incq    %rbp
    cmpq    %r12, %rbp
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
    .p2align 4
.Labs:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lneg:  .quad 0x8000000000000000, 0x8000000000000000
    .p2align 3
.Lc0:       .double 0.0
.Lc1:       .double 1.0
.Lc05:      .double 0.5
.Lc025:     .double 0.25
.Lc010:     .double 0.10
.Lc050:     .double 0.50
.Lc075:     .double 0.75
.Lc085:     .double 0.85
.Lc2:       .double 2.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc1312:    .quad   0x3FF1555555555555   /* 13.0/12 */
.Lcw01:     .double 0.1
.Lcw03:     .double 0.3
.Lcw06:     .double 0.6
.Lc1e99:    .double 1e-99
.Lc1e36:    .double 1e-36

    .section .note.GNU-stack,"",@progbits
