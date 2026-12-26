/*
 * spark_faceflux -- x86-64 assembly translation of the given C routine.
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux);
 *
 * System V AMD64 ABI:
 *   rdi=n  rsi=q  rdx=shock  rcx=hybrid  r8=flux
 *   xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
 *
 * No external calls; all constants are internal.
 *
 * Stack frame (rsp 16-byte aligned):
 *     0   prevp[7]
 *    64   qm[7]
 *   128   qp[7]
 *   192   13/12    200  2/6    208  -7/6   216  11/6
 *   224  -1/6      232  5/6    240  (0.85-0.75)   248 (0.75-0.25)
 *   256   tiny     264  smalldens   272 smallpres  280 cvisc
 *   288   f (flattening)     296  hll flag
 *   320   UL[5]    384 UR[5]   448 FL[5]   512 FR[5]   576 US[5]
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $632, %rsp              /* keep 16-byte alignment */

        movq    %rdi, %r15              /* n     */
        movq    %rsi, %r12              /* q     */
        movq    %rdx, %r13              /* shock */
        movq    %rcx, %rbp              /* hybrid*/
        movq    %r8,  %r14              /* flux  */

        movsd   %xmm0, 256(%rsp)        /* tiny      */
        movsd   %xmm1, 264(%rsp)        /* smalldens */
        movsd   %xmm2, 272(%rsp)        /* smallpres */
        movsd   %xmm3, 280(%rsp)        /* cvisc     */

        /* derived constants (bit-identical to C constant folding) */
        movsd   .Lthirteen(%rip), %xmm0
        divsd   .Ltwelve(%rip), %xmm0
        movsd   %xmm0, 192(%rsp)        /* 13/12 */
        movsd   .Ltwo(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 200(%rsp)        /* 2/6   */
        movsd   .Lmseven(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 208(%rsp)        /* -7/6  */
        movsd   .Leleven(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 216(%rsp)        /* 11/6  */
        movsd   .Lmone(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 224(%rsp)        /* -1/6  */
        movsd   .Lfive(%rip), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, 232(%rsp)        /* 5/6   */
        movsd   .Leightfive(%rip), %xmm0
        subsd   .Lthreequarter(%rip), %xmm0
        movsd   %xmm0, 240(%rsp)        /* 0.85 - 0.75 */
        movsd   .Lthreequarter(%rip), %xmm0
        subsd   .Lonequarter(%rip), %xmm0
        movsd   %xmm0, 248(%rsp)        /* 0.75 - 0.25 */

        movq    $-1, %rbx               /* c = -1 */

/* ============================ main loop over c ===================== */
.Lcloop:
        /* --------------------- flattening(q, c) --------------------- */
        leaq    3(%rbx), %rax           /* cell (c-1) */
        imulq   $56, %rax
        addq    %r12, %rax
        movl    $3, %ecx                /* ii = c-1 .. c+1 */
        movsd   .Lonel(%rip), %xmm15    /* m = 1.0 */
        movabs  $0x7fffffffffffffff, %r9
        movq    %r9, %xmm13             /* abs mask */
.Lfloop:
        movsd   88(%rax), %xmm1         /* Q(ii+1,PRES) */
        subsd   -24(%rax), %xmm1        /* dp */
        andpd   %xmm13, %xmm1           /* ad  */
        movsd   144(%rax), %xmm2        /* Q(ii+2,PRES) */
        subsd   -80(%rax), %xmm2        /* dp2 */
        andpd   %xmm13, %xmm2           /* ad2 */

        comisd  .Ltinye(%rip), %xmm2
        jbe     .Lf_eps
        movapd  %xmm2, %xmm4
        jmp     .Lf_den
.Lf_eps:
        movsd   .Ltinye(%rip), %xmm4
.Lf_den:
        movapd  %xmm1, %xmm5
        divsd   %xmm4, %xmm5            /* beta */

        movsd   40(%rax), %xmm6         /* Q(ii,GAMC) */
        mulsd   32(%rax), %xmm6         /* * Q(ii,PRES) */
        movapd  %xmm1, %xmm7
        divsd   %xmm6, %xmm7            /* z */

        movsd   .Leightfive(%rip), %xmm8
        subsd   %xmm5, %xmm8            /* 0.85 - beta */
        divsd   240(%rsp), %xmm8        /* f */
        movsd   .Lonel(%rip), %xmm9
        minsd   %xmm9, %xmm8
        xorps   %xmm9, %xmm9
        maxsd   %xmm9, %xmm8            /* f in [0,1] */

        movsd   64(%rax), %xmm9         /* Q(ii+1,VELX) */
        movsd   -48(%rax), %xmm10       /* Q(ii-1,VELX) */
        comisd  %xmm10, %xmm9
        jp      .Lf_f1
        jae     .Lf_f1
        movsd   .Lthreequarter(%rip), %xmm9
        subsd   %xmm7, %xmm9            /* 0.75 - z */
        divsd   248(%rsp), %xmm9        /* fz */
        movsd   .Lonel(%rip), %xmm10
        minsd   %xmm10, %xmm9
        xorps   %xmm10, %xmm10
        maxsd   %xmm10, %xmm9           /* fz in [0,1] */
        maxsd   %xmm9, %xmm8            /* f = max(f, fz) */
        jmp     .Lf_mn
.Lf_f1:
        movsd   .Lonel(%rip), %xmm8
.Lf_mn:
        minsd   %xmm8, %xmm15           /* m = min(m, f) */
        addq    $56, %rax
        decl    %ecx
        jne     .Lfloop
        movsd   %xmm15, 288(%rsp)       /* f */

        /* --------------------- reconstruct(q, c, f) ---------------- */
        leaq    4(%rbx), %rdi           /* cell c */
        imulq   $56, %rdi
        addq    %r12, %rdi              /* &Q(c,0) */
        leaq    128(%rsp), %rsi         /* qp */
        leaq    64(%rsp), %rdx          /* qm */
        movl    $7, %r8d
.Lvloop:
        movsd   -112(%rdi), %xmm8       /* s0 = Q(c-2,v) */
        movsd   -56(%rdi),  %xmm9       /* s1 */
        movsd   0(%rdi),    %xmm10      /* s2 */
        movsd   56(%rdi),   %xmm11      /* s3 */
        movsd   112(%rdi),  %xmm12      /* s4 */

        /* --- b1: t = s0 - 2*s1 + s2,  u = s0 - 4*s1 + 3*s2 --- */
        movsd   .Ltwo(%rip), %xmm0
        mulsd   %xmm9, %xmm0            /* 2*s1 */
        movapd  %xmm8, %xmm1
        subsd   %xmm0, %xmm1            /* s0 - 2*s1 */
        addsd   %xmm10, %xmm1           /* t = s0 - 2*s1 + s2 */
        movsd   .Lfour(%rip), %xmm0
        mulsd   %xmm9, %xmm0            /* 4*s1 */
        movapd  %xmm8, %xmm2
        subsd   %xmm0, %xmm2            /* s0-4*s1 */
        movsd   .Lthree(%rip), %xmm0
        mulsd   %xmm10, %xmm0           /* 3*s2 */
        addsd   %xmm0, %xmm2            /* u  */
        mulsd   %xmm1, %xmm1
        mulsd   192(%rsp), %xmm1        /* 13/12 * t*t */
        mulsd   %xmm2, %xmm2
        mulsd   .Lonequarter(%rip), %xmm2
        addsd   %xmm2, %xmm1            /* b1 */

        /* --- b2: t = s1 - 2*s2 + s3,  u = s1 - s3 --- */
        movsd   .Ltwo(%rip), %xmm0
        mulsd   %xmm10, %xmm0
        movapd  %xmm9, %xmm3
        subsd   %xmm0, %xmm3
        addsd   %xmm11, %xmm3           /* t */
        movapd  %xmm9, %xmm4
        subsd   %xmm11, %xmm4           /* u = s1 - s3 */
        mulsd   %xmm3, %xmm3
        mulsd   192(%rsp), %xmm3
        mulsd   %xmm4, %xmm4
        mulsd   .Lonequarter(%rip), %xmm4
        addsd   %xmm4, %xmm3            /* b2 */

        /* --- b3: t = s2 - 2*s3 + s4,  u = 3*s2 - 4*s3 + s4 --- */
        movsd   .Ltwo(%rip), %xmm0
        mulsd   %xmm11, %xmm0
        movapd  %xmm10, %xmm5
        subsd   %xmm0, %xmm5
        addsd   %xmm12, %xmm5           /* t */
        movsd   .Lthree(%rip), %xmm0
        mulsd   %xmm10, %xmm0           /* 3*s2 */
        movsd   .Lfour(%rip), %xmm6
        mulsd   %xmm11, %xmm6           /* 4*s3 */
        subsd   %xmm6, %xmm0
        addsd   %xmm12, %xmm0           /* u */
        mulsd   %xmm5, %xmm5
        mulsd   192(%rsp), %xmm5
        mulsd   %xmm0, %xmm0
        mulsd   .Lonequarter(%rip), %xmm0
        addsd   %xmm0, %xmm5            /* b3 */

        /* --- tau and smoothed betas --- */
        movapd  %xmm1, %xmm2
        subsd   %xmm5, %xmm2            /* b1 - b3 */
        movabs  $0x7fffffffffffffff, %r9
        movq    %r9, %xmm13
        andpd   %xmm13, %xmm2           /* tau */

        movapd  %xmm1, %xmm0
        addsd   .Lep36(%rip), %xmm0
        movapd  %xmm2, %xmm13
        divsd   %xmm0, %xmm13
        addsd   .Lonel(%rip), %xmm13
        movapd  %xmm13, %xmm1           /* b1 */

        movapd  %xmm3, %xmm0
        addsd   .Lep36(%rip), %xmm0
        movapd  %xmm2, %xmm13
        divsd   %xmm0, %xmm13
        addsd   .Lonel(%rip), %xmm13
        movapd  %xmm13, %xmm3           /* b2 */

        movapd  %xmm5, %xmm0
        addsd   .Lep36(%rip), %xmm0
        divsd   %xmm0, %xmm2
        addsd   .Lonel(%rip), %xmm2
        movapd  %xmm2, %xmm5            /* b3 */

        /* --- up --- */
        movsd   .Lp01(%rip), %xmm13
        mulsd   %xmm1, %xmm13           /* a1 = 0.1*b1 */
        movsd   .Lp06(%rip), %xmm14
        mulsd   %xmm3, %xmm14           /* a2 = 0.6*b2 */
        movsd   .Lp03(%rip), %xmm15
        mulsd   %xmm5, %xmm15           /* a3 = 0.3*b3 */
        movapd  %xmm13, %xmm0
        addsd   %xmm14, %xmm0
        addsd   %xmm15, %xmm0
        movsd   .Lonel(%rip), %xmm2
        divsd   %xmm0, %xmm2            /* inv */
        mulsd   %xmm2, %xmm13
        mulsd   %xmm2, %xmm14
        mulsd   %xmm2, %xmm15

        movsd   200(%rsp), %xmm0        /* 2/6 * s0 */
        mulsd   %xmm8, %xmm0
        movsd   208(%rsp), %xmm6        /* -7/6 * s1 */
        mulsd   %xmm9, %xmm6
        addsd   %xmm6, %xmm0
        movsd   216(%rsp), %xmm6        /* 11/6 * s2 */
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm0
        mulsd   %xmm13, %xmm0

        movsd   224(%rsp), %xmm6        /* -1/6 * s1 */
        mulsd   %xmm9, %xmm6
        movsd   232(%rsp), %xmm7        /* 5/6 * s2  */
        mulsd   %xmm10, %xmm7
        addsd   %xmm7, %xmm6
        movsd   200(%rsp), %xmm7        /* 2/6 * s3  */
        mulsd   %xmm11, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm14, %xmm6
        addsd   %xmm6, %xmm0

        movsd   200(%rsp), %xmm6        /* 2/6 * s2  */
        mulsd   %xmm10, %xmm6
        movsd   232(%rsp), %xmm7        /* 5/6 * s3  */
        mulsd   %xmm11, %xmm7
        addsd   %xmm7, %xmm6
        movsd   224(%rsp), %xmm7        /* -1/6 * s4 */
        mulsd   %xmm12, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm15, %xmm6
        addsd   %xmm6, %xmm0            /* up */

        movsd   288(%rsp), %xmm2        /* f */
        mulsd   %xmm2, %xmm0
        movsd   .Lonel(%rip), %xmm6
        subsd   %xmm2, %xmm6
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm0, (%rsi)           /* qp[v] = up (provisional) */

        /* --- um --- */
        movsd   .Lp03(%rip), %xmm13
        mulsd   %xmm1, %xmm13           /* a1 = 0.3*b1 */
        movsd   .Lp06(%rip), %xmm14
        mulsd   %xmm3, %xmm14           /* a2 = 0.6*b2 */
        movsd   .Lp01(%rip), %xmm15
        mulsd   %xmm5, %xmm15           /* a3 = 0.1*b3 */
        movapd  %xmm13, %xmm0
        addsd   %xmm14, %xmm0
        addsd   %xmm15, %xmm0
        movsd   .Lonel(%rip), %xmm2
        divsd   %xmm0, %xmm2
        mulsd   %xmm2, %xmm13
        mulsd   %xmm2, %xmm14
        mulsd   %xmm2, %xmm15

        movsd   224(%rsp), %xmm0        /* -1/6 * s0 */
        mulsd   %xmm8, %xmm0
        movsd   232(%rsp), %xmm6        /* 5/6 * s1  */
        mulsd   %xmm9, %xmm6
        addsd   %xmm6, %xmm0
        movsd   200(%rsp), %xmm6        /* 2/6 * s2  */
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm0
        mulsd   %xmm13, %xmm0

        movsd   200(%rsp), %xmm6        /* 2/6 * s1  */
        mulsd   %xmm9, %xmm6
        movsd   232(%rsp), %xmm7        /* 5/6 * s2  */
        mulsd   %xmm10, %xmm7
        addsd   %xmm7, %xmm6
        movsd   224(%rsp), %xmm7        /* -1/6 * s3 */
        mulsd   %xmm11, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm14, %xmm6
        addsd   %xmm6, %xmm0

        movsd   216(%rsp), %xmm6        /* 11/6 * s2  */
        mulsd   %xmm10, %xmm6
        movsd   208(%rsp), %xmm7        /* -7/6 * s3  */
        mulsd   %xmm11, %xmm7
        addsd   %xmm7, %xmm6
        movsd   200(%rsp), %xmm7        /* 2/6 * s4   */
        mulsd   %xmm12, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm15, %xmm6
        addsd   %xmm6, %xmm0            /* um */

        movsd   288(%rsp), %xmm2        /* f */
        mulsd   %xmm2, %xmm0
        movsd   .Lonel(%rip), %xmm6
        subsd   %xmm2, %xmm6
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm0            /* um */

        /* --- limiter: if ((up-s2)*(s2-um) <= 0) both = s2 --- */
        movsd   (%rsi), %xmm6           /* up */
        movapd  %xmm6, %xmm7
        subsd   %xmm10, %xmm7           /* up - s2 */
        movapd  %xmm10, %xmm13
        subsd   %xmm0, %xmm13           /* s2 - um */
        mulsd   %xmm13, %xmm7
        xorps   %xmm14, %xmm14
        comisd  %xmm14, %xmm7
        jp      .Lnolim
        ja      .Lnolim
        movsd   %xmm10, (%rsi)
        movapd  %xmm10, %xmm0
.Lnolim:
        movsd   %xmm0, (%rdx)           /* qm[v] = um */

        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rdi
        decl    %r8d
        jne     .Lvloop

        /* --------- density / pressure floors --------- */
        movsd   128(%rsp), %xmm0
        comisd  264(%rsp), %xmm0
        jp      .Lfx1
        jnb     .Lfx1
        movsd   264(%rsp), %xmm0
        movsd   %xmm0, 128(%rsp)
.Lfx1:
        movsd   160(%rsp), %xmm0
        comisd  272(%rsp), %xmm0
        jp      .Lfx2
        jnb     .Lfx2
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)
.Lfx2:
        movsd   64(%rsp), %xmm0
        comisd  264(%rsp), %xmm0
        jp      .Lfx3
        jnb     .Lfx3
        movsd   264(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp)
.Lfx3:
        movsd   96(%rsp), %xmm0
        comisd  272(%rsp), %xmm0
        jp      .Lfx4
        jnb     .Lfx4
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 96(%rsp)
.Lfx4:

        /* ------------- flux: only for c >= 0 ------------- */
        testq   %rbx, %rbx
        js      .Lnoflux

        /* hll = hybrid && (shock[c] || shock[c+1]) */
        xorl    %eax, %eax
        testq   %rbp, %rbp
        je      .Lnoh
        movq    (%r13,%rbx,8), %rcx
        testq   %rcx, %rcx
        jne     .Lish
        movq    8(%r13,%rbx,8), %rcx
        testq   %rcx, %rcx
        je      .Lnoh
.Lish:
        movl    $1, %eax
.Lnoh:
        movq    %rax, 296(%rsp)

        leaq    (%rbx,%rbx,4), %rdx
        leaq    (%r14,%rdx,8), %rdx     /* F = flux + 5*c */
        movq    %rsp, %rsi              /* L = prevp */
        leaq    64(%rsp), %rdi          /* R = qm    */

        /* --- early-out: 0 < state < tiny --- */
        movsd   256(%rsp), %xmm6        /* tiny */
        movsd   0(%rsi), %xmm0          /* rL */
        comisd  %xmm6, %xmm0
        jae     .Lri0
        xorps   %xmm7, %xmm7
        comisd  %xmm7, %xmm0
        ja      .LzeroF
.Lri0:
        movsd   0(%rdi), %xmm0          /* rR */
        comisd  %xmm6, %xmm0
        jae     .Lri1
        xorps   %xmm7, %xmm7
        comisd  %xmm7, %xmm0
        ja      .LzeroF
.Lri1:
        movsd   32(%rsi), %xmm0         /* pL */
        comisd  %xmm6, %xmm0
        jae     .Lri2
        xorps   %xmm7, %xmm7
        comisd  %xmm7, %xmm0
        ja      .LzeroF
.Lri2:
        movsd   32(%rdi), %xmm0         /* pR */
        comisd  %xmm6, %xmm0
        jae     .Lri3
        xorps   %xmm7, %xmm7
        comisd  %xmm7, %xmm0
        ja      .LzeroF
.Lri3:
        /* --- sound speeds and wave speeds --- */
        movsd   40(%rsi), %xmm0
        mulsd   32(%rsi), %xmm0
        divsd   0(%rsi), %xmm0
        sqrtsd  %xmm0, %xmm8            /* cL */
        movsd   40(%rdi), %xmm1
        mulsd   32(%rdi), %xmm1
        divsd   0(%rdi), %xmm1
        sqrtsd  %xmm1, %xmm9            /* cR */
        movsd   8(%rsi), %xmm2          /* uL */
        movsd   8(%rdi), %xmm3          /* uR */
        movapd  %xmm2, %xmm4
        subsd   %xmm8, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm9, %xmm5
        minsd   %xmm5, %xmm4
        movapd  %xmm4, %xmm10           /* SL */
        movapd  %xmm2, %xmm4
        addsd   %xmm8, %xmm4
        movapd  %xmm3, %xmm5
        addsd   %xmm9, %xmm5
        maxsd   %xmm5, %xmm4
        movapd  %xmm4, %xmm11           /* SR */

        /* --- UL and FL --- */
        movsd   0(%rsi), %xmm0
        movsd   %xmm0, 320(%rsp)        /* UL[0] */
        movsd   8(%rsi), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 328(%rsp)        /* UL[1] */
        movsd   16(%rsi), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 336(%rsp)        /* UL[2] */
        movsd   24(%rsi), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, 344(%rsp)        /* UL[3] */
        movsd   8(%rsi), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%rsi), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%rsi), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4            /* u2L */
        movsd   0(%rsi), %xmm5
        mulsd   .Lhalf(%rip), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   48(%rsi), %xmm5
        movsd   %xmm5, 352(%rsp)        /* UL[4] */

        movsd   328(%rsp), %xmm0
        movsd   %xmm0, 448(%rsp)        /* FL[0] */
        movsd   8(%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   32(%rsi), %xmm0
        movsd   %xmm0, 456(%rsp)        /* FL[1] */
        movsd   328(%rsp), %xmm0
        mulsd   16(%rsi), %xmm0
        movsd   %xmm0, 464(%rsp)        /* FL[2] */
        movsd   328(%rsp), %xmm0
        mulsd   24(%rsi), %xmm0
        movsd   %xmm0, 472(%rsp)        /* FL[3] */
        movsd   352(%rsp), %xmm0
        addsd   32(%rsi), %xmm0
        mulsd   8(%rsi), %xmm0
        movsd   %xmm0, 480(%rsp)        /* FL[4] */

        /* --- UR and FR --- */
        movsd   0(%rdi), %xmm0
        movsd   %xmm0, 384(%rsp)        /* UR[0] */
        movsd   8(%rdi), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 392(%rsp)        /* UR[1] */
        movsd   16(%rdi), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 400(%rsp)        /* UR[2] */
        movsd   24(%rdi), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, 408(%rsp)        /* UR[3] */
        movsd   8(%rdi), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%rdi), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%rdi), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4            /* u2R */
        movsd   0(%rdi), %xmm5
        mulsd   .Lhalf(%rip), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   48(%rdi), %xmm5
        movsd   %xmm5, 416(%rsp)        /* UR[4] */

        movsd   392(%rsp), %xmm0
        movsd   %xmm0, 512(%rsp)        /* FR[0] */
        movsd   8(%rdi), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   32(%rdi), %xmm0
        movsd   %xmm0, 520(%rsp)        /* FR[1] */
        movsd   392(%rsp), %xmm0
        mulsd   16(%rdi), %xmm0
        movsd   %xmm0, 528(%rsp)        /* FR[2] */
        movsd   392(%rsp), %xmm0
        mulsd   24(%rdi), %xmm0
        movsd   %xmm0, 536(%rsp)        /* FR[3] */
        movsd   416(%rsp), %xmm0
        addsd   32(%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   %xmm0, 544(%rsp)        /* FR[4] */

        /* --- HLL / HLLC dispatch --- */
        movq    296(%rsp), %rax
        testq   %rax, %rax
        jne     .Lhll

        /* HLLC */
        xorps   %xmm0, %xmm0
        comisd  %xmm0, %xmm10           /* SL vs 0 */
        jae     .LcopyFL                /* SL >= 0 -> F = FL */

        /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
                / (rR*(SR-uR) - rL*(SL-uL)) */
        movsd   0(%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        movapd  %xmm11, %xmm1
        subsd   8(%rdi), %xmm1          /* SR - uR */
        mulsd   %xmm1, %xmm0            /* t1 */
        movsd   0(%rsi), %xmm2
        mulsd   8(%rsi), %xmm2
        movapd  %xmm10, %xmm3
        subsd   8(%rsi), %xmm3          /* SL - uL */
        mulsd   %xmm3, %xmm2            /* t2 */
        subsd   %xmm2, %xmm0
        addsd   32(%rsi), %xmm0
        subsd   32(%rdi), %xmm0
        movsd   0(%rdi), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   0(%rsi), %xmm5
        mulsd   %xmm3, %xmm5
        subsd   %xmm5, %xmm4            /* denom */
        divsd   %xmm4, %xmm0            /* qs */
        movapd  %xmm0, %xmm7

        /* nL, dL, ps */
        movapd  %xmm10, %xmm8
        subsd   8(%rsi), %xmm8          /* nL */
        movapd  %xmm10, %xmm9
        subsd   %xmm7, %xmm9            /* dL */
        movsd   0(%rsi), %xmm0
        mulsd   %xmm8, %xmm0
        movapd  %xmm7, %xmm1
        subsd   8(%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   32(%rsi), %xmm0         /* ps */
        movapd  %xmm0, %xmm13

        xorps   %xmm6, %xmm6
        comisd  %xmm6, %xmm7
        jae     .LqsA
        comisd  %xmm6, %xmm11
        jae     .LqsB
        movq    $512, %r9               /* F = FR */
        jmp     .Lcopy5

.LqsA:
        movsd   320(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 576(%rsp)        /* US[0] */
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, 584(%rsp)        /* US[1] */
        movsd   336(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 592(%rsp)        /* US[2] */
        movsd   344(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 600(%rsp)        /* US[3] */
        movsd   352(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movapd  %xmm13, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   32(%rsi), %xmm2
        mulsd   8(%rsi), %xmm2
        subsd   %xmm2, %xmm1
        divsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 608(%rsp)        /* US[4] */
        movapd  %xmm10, %xmm14          /* S = SL */
        movq    $320, %r8               /* U  = UL */
        movq    $448, %r9               /* FF = FL */
        jmp     .Lfout

.LqsB:
        movapd  %xmm11, %xmm8
        subsd   8(%rdi), %xmm8          /* nR */
        movapd  %xmm11, %xmm9
        subsd   %xmm7, %xmm9            /* dR */
        movsd   384(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 576(%rsp)
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, 584(%rsp)
        movsd   400(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 592(%rsp)
        movsd   408(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 600(%rsp)
        movsd   416(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0
        movapd  %xmm13, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   32(%rdi), %xmm2
        mulsd   8(%rdi), %xmm2
        subsd   %xmm2, %xmm1
        divsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 608(%rsp)
        movapd  %xmm11, %xmm14          /* S = SR */
        movq    $384, %r8               /* U  = UR */
        movq    $512, %r9               /* FF = FR */

.Lfout:
        movq    $576, %r10              /* US */
        movq    $5, %rcx
.LfoutL:
        movsd   (%rsp,%r9), %xmm0       /* FF[v] */
        movsd   (%rsp,%r8), %xmm1       /* U[v]  */
        movsd   (%rsp,%r10), %xmm2      /* US[v] */
        subsd   %xmm1, %xmm2
        mulsd   %xmm14, %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        decl    %ecx
        jne     .LfoutL
        jmp     .Lvisc

        /* --------- HLL --------- */
.Lhll:
        xorps   %xmm0, %xmm0
        comisd  %xmm0, %xmm10           /* SL vs 0 */
        jbe     .Lh1                    /* not (SL > 0) */
        movq    $448, %r9               /* F = FL */
        jmp     .Lcopy5
.Lh1:
        comisd  %xmm0, %xmm11           /* SR vs 0 */
        jp      .Lhfor                  /* NaN -> formula */
        jb      .Lh2                    /* SR < 0 -> F = FR */
.Lhfor:
        movapd  %xmm11, %xmm1
        subsd   %xmm10, %xmm1           /* SR - SL */
        movapd  %xmm11, %xmm13
        mulsd   %xmm10, %xmm13          /* SR * SL */
        movq    $448, %r8               /* FL */
        movq    $512, %r9               /* FR */
        movq    $320, %r10              /* UL */
        movq    $384, %r11              /* UR */
        movq    $5, %rcx
.Lhloop:
        movsd   (%rsp,%r8), %xmm2
        mulsd   %xmm11, %xmm2
        movsd   (%rsp,%r9), %xmm3
        mulsd   %xmm10, %xmm3
        subsd   %xmm3, %xmm2
        movsd   (%rsp,%r11), %xmm4
        subsd   (%rsp,%r10), %xmm4
        mulsd   %xmm13, %xmm4
        addsd   %xmm4, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, (%rdx)
        addq    $8, %rdx
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        decl    %ecx
        jne     .Lhloop
        jmp     .Lvisc
.Lh2:
        movq    $512, %r9               /* F = FR */
        jmp     .Lcopy5

.LcopyFL:
        movq    $448, %r9               /* F = FL */
.Lcopy5:
        movq    $5, %rcx
.Lc5L:
        movsd   (%rsp,%r9), %xmm0
        movsd   %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %r9
        decl    %ecx
        jne     .Lc5L
        jmp     .Lvisc

.LzeroF:
        xorps   %xmm0, %xmm0
        movsd   %xmm0, 0(%rdx)
        movsd   %xmm0, 8(%rdx)
        movsd   %xmm0, 16(%rdx)
        movsd   %xmm0, 24(%rdx)
        movsd   %xmm0, 32(%rdx)

        /* ------------- artificial viscosity ------------- */
.Lvisc:
        leaq    (%rbx,%rbx,4), %rdx
        leaq    (%r14,%rdx,8), %rdx     /* F */
        leaq    3(%rbx), %rax
        imulq   $56, %rax
        addq    %r12, %rax              /* a = Q(c-1, 0) */
        leaq    56(%rax), %rcx          /* b = Q(c, 0)   */

        movsd   8(%rax), %xmm0
        subsd   8(%rcx), %xmm0          /* d = -(b[VELX]-a[VELX]) */
        xorps   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0            /* d > 0 ? d : 0 */
        mulsd   280(%rsp), %xmm0        /* avisc */
        movapd  %xmm0, %xmm7

        /* ea */
        movsd   0(%rax), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        movsd   8(%rax), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rax), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rax), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm1, %xmm0
        addsd   48(%rax), %xmm0         /* ea */
        movapd  %xmm0, %xmm8

        /* eb */
        movsd   0(%rcx), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        movsd   8(%rcx), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rcx), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rcx), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm1, %xmm0
        addsd   48(%rcx), %xmm0         /* eb */
        movapd  %xmm0, %xmm9

        /* F[0] += avisc * (aD - bD) */
        movsd   0(%rax), %xmm1
        subsd   0(%rcx), %xmm1
        mulsd   %xmm7, %xmm1
        movsd   0(%rdx), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 0(%rdx)

        /* F[1] += avisc * (aD*aX - bD*bX) */
        movsd   0(%rax), %xmm1
        mulsd   8(%rax), %xmm1
        movsd   0(%rcx), %xmm2
        mulsd   8(%rcx), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   8(%rdx), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 8(%rdx)

        /* F[2] += avisc * (aD*aY - bD*bY) */
        movsd   0(%rax), %xmm1
        mulsd   16(%rax), %xmm1
        movsd   0(%rcx), %xmm2
        mulsd   16(%rcx), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   16(%rdx), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 16(%rdx)

        /* F[3] += avisc * (aD*aZ - bD*bZ) */
        movsd   0(%rax), %xmm1
        mulsd   24(%rax), %xmm1
        movsd   0(%rcx), %xmm2
        mulsd   24(%rcx), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   24(%rdx), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 24(%rdx)

        /* F[4] += avisc * (ea - eb) */
        movapd  %xmm8, %xmm1
        subsd   %xmm9, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   32(%rdx), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 32(%rdx)

        /* ---------------- prevp = qp ---------------- */
.Lnoflux:
        movdqu  128(%rsp), %xmm0
        movdqu  144(%rsp), %xmm1
        movdqu  160(%rsp), %xmm2
        movsd   176(%rsp), %xmm3
        movdqu  %xmm0, 0(%rsp)
        movdqu  %xmm1, 16(%rsp)
        movdqu  %xmm2, 32(%rsp)
        movsd   %xmm3, 48(%rsp)

        addq    $1, %rbx
        cmpq    %r15, %rbx
        jle     .Lcloop

        addq    $632, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

/* ------------------------------- constants -------------------------- */
        .section .rodata
        .align 8
.Lonel:         .double 1.0
.Ltwo:          .double 2.0
.Lthree:        .double 3.0
.Lfour:         .double 4.0
.Lfive:         .double 5.0
.Lsix:          .double 6.0
.Lmseven:       .double -7.0
.Leleven:       .double 11.0
.Ltwelve:       .double 12.0
.Lthirteen:     .double 13.0
.Lmone:         .double -1.0
.Lhalf:         .double 0.5
.Lonequarter:   .double 0.25
.Lthreequarter: .double 0.75
.Leightfive:    .double 0.85
.Lp01:          .double 0.1
.Lp03:          .double 0.3
.Lp06:          .double 0.6
.Ltinye:        .double 1.0e-99
.Lep36:         .double 1.0e-36
