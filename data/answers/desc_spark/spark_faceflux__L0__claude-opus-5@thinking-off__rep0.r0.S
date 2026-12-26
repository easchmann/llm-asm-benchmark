/* spark_faceflux: x86-64 AT&T syntax, SSE2/AVX
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux(stack actually)
 * Actually: rdi=n, rsi=q, rdx=shock, rcx=hybrid,
 *           xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc,
 *           r8=flux
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

/* ---- stack frame layout (relative to %rbp) ----
 *  -8   : saved n
 *  -16  : q base pointer (points at Q(0,0) i.e. q + 7*4*8 = q+224)
 *  -24  : shock pointer
 *  -32  : hybrid
 *  -40  : flux pointer
 *  -48  : tiny
 *  -56  : smalldens
 *  -64  : smallpres
 *  -72  : cvisc
 *  -80  : current cell index c
 *  -88  : scratch
 *  -96  : scratch
 * -160  : prevp[7]  (56 bytes, use 64)
 * -224  : qm[7]
 * -288  : qp[7]
 * -352  : UL[5]
 * -416  : UR[5]
 * -480  : FL[5]
 * -544  : FR[5]
 * -608  : US[5]
 * -672  : misc riemann scratch
 */

#define S_N        -8
#define S_Q        -16
#define S_SHOCK    -24
#define S_HYBRID   -32
#define S_FLUX     -40
#define S_TINY     -48
#define S_SDENS    -56
#define S_SPRES    -64
#define S_CVISC    -72
#define S_C        -80
#define S_T0       -88
#define S_T1       -96
#define S_T2       -104
#define S_T3       -112
#define S_T4       -120
#define S_T5       -128
#define S_PREVP    -192
#define S_QM       -256
#define S_QP       -320
#define S_UL       -384
#define S_UR       -448
#define S_FL       -512
#define S_FR       -576
#define S_US       -640
#define S_SL       -648
#define S_SR       -656
#define S_QS       -664
#define S_PS       -672
#define S_NL       -680
#define S_DL       -688
#define S_NR       -696
#define S_DR       -704
#define S_HLL      -712
#define S_FPTR     -720
#define S_FFPTR    -728
#define S_UPTR     -736
#define S_SVAL     -744

        .align 16
spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $896, %rsp
        andq    $-32, %rsp          /* realign; rbp-relative offsets stay valid */

        /* NOTE: we must not clobber the rbp-relative area; rsp is below it. */

        movq    %rdi, S_N(%rbp)
        leaq    224(%rsi), %rax     /* base so that Q(i,v) = base[7*i+v] */
        movq    %rax, S_Q(%rbp)
        movq    %rdx, S_SHOCK(%rbp)
        movq    %rcx, S_HYBRID(%rbp)
        movq    %r8,  S_FLUX(%rbp)
        vmovsd  %xmm0, S_TINY(%rbp)
        vmovsd  %xmm1, S_SDENS(%rbp)
        vmovsd  %xmm2, S_SPRES(%rbp)
        vmovsd  %xmm3, S_CVISC(%rbp)

        movq    $-1, S_C(%rbp)

/* ================= main loop over c = -1 .. n ================= */
.Lloop:
        movq    S_C(%rbp), %rax
        cmpq    S_N(%rbp), %rax
        jg      .Ldone

        /* ---------- flattening(q, c) -> xmm15 (keep in S_T0) ---------- */
        /* m = 1.0 */
        vmovsd  .LC_one(%rip), %xmm15

        movq    S_C(%rbp), %rbx
        decq    %rbx                /* ii = c-1 */
        leaq    2(%rbx), %r12       /* limit: ii <= c+1 -> r12 = c+2 exclusive */

.Lflat_loop:
        cmpq    %r12, %rbx
        jge     .Lflat_done

        /* pointer to Q(ii,0) */
        movq    S_Q(%rbp), %rax
        imulq   $56, %rbx, %rcx     /* 7*8 bytes per cell */
        addq    %rcx, %rax          /* rax = &Q(ii,0) */

        /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
        vmovsd  56+32(%rax), %xmm0
        vsubsd  -56+32(%rax), %xmm0, %xmm0
        /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
        vmovsd  112+32(%rax), %xmm1
        vsubsd  -112+32(%rax), %xmm1, %xmm1

        /* ad = |dp|, ad2 = |dp2| */
        vandpd  .LC_absmask(%rip), %xmm0, %xmm0   /* ad */
        vandpd  .LC_absmask(%rip), %xmm1, %xmm1   /* ad2 */

        /* den = max(ad2, 1e-99) */
        vmaxsd  .LC_1em99(%rip), %xmm1, %xmm1
        /* beta = ad/den */
        vdivsd  %xmm1, %xmm0, %xmm2               /* beta */

        /* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) */
        vmovsd  40(%rax), %xmm3                   /* gamc */
        vmulsd  32(%rax), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm3               /* z */

        /* f = (0.85 - beta)/(0.85-0.75) = (0.85-beta)*10 */
        vmovsd  .LC_p85(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vmulsd  .LC_ten(%rip), %xmm4, %xmm4
        /* f = min(f,1); f = max(f,0) */
        vminsd  .LC_one(%rip), %xmm4, %xmm4
        vmaxsd  .LC_zero(%rip), %xmm4, %xmm4

        /* if (Q(ii+1,VELX) < Q(ii-1,VELX)) */
        vmovsd  56+8(%rax), %xmm5
        vmovsd  -56+8(%rax), %xmm6
        vcomisd %xmm5, %xmm6                      /* compare: xmm6 vs xmm5 */
        jbe     .Lflat_else                       /* if !(xmm6 > xmm5) -> else */
        /* here Q(ii-1,VELX) > Q(ii+1,VELX)  i.e. Q(ii+1)<Q(ii-1) */

        /* fz = (0.75 - z)/(0.75-0.25) = (0.75-z)*2 */
        vmovsd  .LC_p75(%rip), %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm7, %xmm7
        vminsd  .LC_one(%rip), %xmm7, %xmm7
        vmaxsd  %xmm7, %xmm4, %xmm4               /* f = max(f, fz) */
        jmp     .Lflat_have_f
.Lflat_else:
        vmovsd  .LC_one(%rip), %xmm4
.Lflat_have_f:
        vminsd  %xmm4, %xmm15, %xmm15             /* m = min(m,f) */

        incq    %rbx
        jmp     .Lflat_loop
.Lflat_done:
        vmovsd  %xmm15, S_T0(%rbp)                /* f (flattening) */

        /* ---------- reconstruct(q, c, f, ...) ---------- */
        movq    S_Q(%rbp), %r13
        movq    S_C(%rbp), %rax
        imulq   $56, %rax, %rax
        addq    %rax, %r13                        /* r13 = &Q(c,0) */

        xorq    %r14, %r14                        /* v = 0 */
.Lrec_loop:
        cmpq    $7, %r14
        jge     .Lrec_done

        leaq    (%r13,%r14,8), %rcx               /* &Q(c,v) */
        vmovsd  -112(%rcx), %xmm0                 /* s0 = Q(c-2,v) */
        vmovsd  -56(%rcx),  %xmm1                 /* s1 */
        vmovsd  (%rcx),     %xmm2                 /* s2 */
        vmovsd  56(%rcx),   %xmm3                 /* s3 */
        vmovsd  112(%rcx),  %xmm4                 /* s4 */

        /* b1: t = s0 - 2 s1 + s2 ; u = s0 - 4 s1 + 3 s2 */
        vaddsd  %xmm1, %xmm1, %xmm5               /* 2 s1 */
        vsubsd  %xmm5, %xmm0, %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6               /* t */
        vmulsd  %xmm6, %xmm6, %xmm6               /* t*t */
        vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
        vaddsd  %xmm5, %xmm5, %xmm7               /* 4 s1 */
        vsubsd  %xmm7, %xmm0, %xmm7
        vmovsd  %xmm2, %xmm8, %xmm8
        vaddsd  %xmm2, %xmm2, %xmm8
        vaddsd  %xmm2, %xmm8, %xmm8               /* 3 s2 */
        vaddsd  %xmm8, %xmm7, %xmm7               /* u */
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm9               /* b1 */

        /* b2: t = s1 - 2 s2 + s3 ; u = s1 - s3 */
        vaddsd  %xmm2, %xmm2, %xmm5               /* 2 s2 */
        vsubsd  %xmm5, %xmm1, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
        vsubsd  %xmm3, %xmm1, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm10              /* b2 */

        /* b3: t = s2 - 2 s3 + s4 ; u = 3 s2 - 4 s3 + s4 */
        vaddsd  %xmm3, %xmm3, %xmm5               /* 2 s3 */
        vsubsd  %xmm5, %xmm2, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
        vaddsd  %xmm2, %xmm2, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7               /* 3 s2 */
        vaddsd  %xmm5, %xmm5, %xmm8               /* 4 s3 */
        vsubsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7               /* u */
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm11              /* b3 */

        /* tau = |b1 - b3| */
        vsubsd  %xmm11, %xmm9, %xmm12
        vandpd  .LC_absmask(%rip), %xmm12, %xmm12 /* tau */

        vmovsd  .LC_1em36(%rip), %xmm13
        vmovsd  .LC_one(%rip), %xmm14

        vaddsd  %xmm13, %xmm9, %xmm9
        vdivsd  %xmm9, %xmm12, %xmm9
        vaddsd  %xmm14, %xmm9, %xmm9              /* b1' */
        vaddsd  %xmm13, %xmm10, %xmm10
        vdivsd  %xmm10, %xmm12, %xmm10
        vaddsd  %xmm14, %xmm10, %xmm10            /* b2' */
        vaddsd  %xmm13, %xmm11, %xmm11
        vdivsd  %xmm11, %xmm12, %xmm11
        vaddsd  %xmm14, %xmm11, %xmm11            /* b3' */

        /* ---- up ---- */
        vmulsd  .LC_p1(%rip), %xmm9,  %xmm5       /* a1 = .1*b1 */
        vmulsd  .LC_p6(%rip), %xmm10, %xmm6       /* a2 = .6*b2 */
        vmulsd  .LC_p3(%rip), %xmm11, %xmm7       /* a3 = .3*b3 */
        vaddsd  %xmm6, %xmm5, %xmm8
        vaddsd  %xmm7, %xmm8, %xmm8
        vmovsd  .LC_one(%rip), %xmm13
        vdivsd  %xmm8, %xmm13, %xmm8              /* inv */

        /* p1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
        vmulsd  .LC_2_6(%rip), %xmm0, %xmm12
        vmovsd  .LC_m7_6(%rip), %xmm14
        vmulsd  %xmm1, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm12, %xmm12
        vmovsd  .LC_11_6(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm12, %xmm12            /* p1 */
        vmulsd  %xmm5, %xmm12, %xmm12
        vmulsd  %xmm8, %xmm12, %xmm12             /* inv*a1*p1 */

        /* p2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
        vmovsd  .LC_m1_6(%rip), %xmm14
        vmulsd  %xmm1, %xmm14, %xmm13
        vmovsd  .LC_5_6(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmovsd  .LC_2_6(%rip), %xmm14
        vmulsd  %xmm3, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm6, %xmm13, %xmm13
        vmulsd  %xmm8, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12

        /* p3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
        vmovsd  .LC_2_6(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm13
        vmovsd  .LC_5_6(%rip), %xmm14
        vmulsd  %xmm3, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmovsd  .LC_m1_6(%rip), %xmm14
        vmulsd  %xmm4, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm7, %xmm13, %xmm13
        vmulsd  %xmm8, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12            /* up (raw) */

        /* up = f*up + (1-f)*s2 */
        vmovsd  S_T0(%rbp), %xmm14                /* f */
        vmulsd  %xmm14, %xmm12, %xmm12
        vmovsd  .LC_one(%rip), %xmm13
        vsubsd  %xmm14, %xmm13, %xmm13            /* 1-f */
        vmulsd  %xmm2, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12            /* up */
        vmovsd  %xmm12, S_T1(%rbp)                /* save up */

        /* ---- um ---- */
        vmulsd  .LC_p3(%rip), %xmm9,  %xmm5       /* a1 = .3*b1 */
        vmulsd  .LC_p6(%rip), %xmm10, %xmm6       /* a2 = .6*b2 */
        vmulsd  .LC_p1(%rip), %xmm11, %xmm7       /* a3 = .1*b3 */
        vaddsd  %xmm6, %xmm5, %xmm8
        vaddsd  %xmm7, %xmm8, %xmm8
        vmovsd  .LC_one(%rip), %xmm13
        vdivsd  %xmm8, %xmm13, %xmm8              /* inv */

        /* m1 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
        vmovsd  .LC_m1_6(%rip), %xmm14
        vmulsd  %xmm0, %xmm14, %xmm12
        vmovsd  .LC_5_6(%rip), %xmm14
        vmulsd  %xmm1, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm12, %xmm12
        vmovsd  .LC_2_6(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm12, %xmm12
        vmulsd  %xmm5, %xmm12, %xmm12
        vmulsd  %xmm8, %xmm12, %xmm12

        /* m2 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
        vmovsd  .LC_2_6(%rip), %xmm14
        vmulsd  %xmm1, %xmm14, %xmm13
        vmovsd  .LC_5_6(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmovsd  .LC_m1_6(%rip), %xmm14
        vmulsd  %xmm3, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm6, %xmm13, %xmm13
        vmulsd  %xmm8, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12

        /* m3 = 11/6 s2 - 7/6 s3 + 2/6 s4 */
        vmovsd  .LC_11_6(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm13
        vmovsd  .LC_m7_6(%rip), %xmm14
        vmulsd  %xmm3, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmovsd  .LC_2_6(%rip), %xmm14
        vmulsd  %xmm4, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm7, %xmm13, %xmm13
        vmulsd  %xmm8, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12            /* um raw */

        vmovsd  S_T0(%rbp), %xmm14                /* f */
        vmulsd  %xmm14, %xmm12, %xmm12
        vmovsd  .LC_one(%rip), %xmm13
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm2, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12            /* um */

        /* monotonicity check: (up - s2)*(s2 - um) <= 0 -> both = s2 */
        vmovsd  S_T1(%rbp), %xmm5                 /* up */
        vsubsd  %xmm2, %xmm5, %xmm6               /* up - s2 */
        vsubsd  %xmm12, %xmm2, %xmm7              /* s2 - um */
        vmulsd  %xmm7, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        vcomisd %xmm6, %xmm7                      /* 0 vs prod */
        jb      .Lrec_keep                        /* 0 < prod -> keep */
        /* prod <= 0 or unordered -> set both to s2 */
        vmovapd %xmm2, %xmm5
        vmovapd %xmm2, %xmm12
.Lrec_keep:
        /* store qp[v] = up(xmm5), qm[v] = um(xmm12) */
        leaq    S_QP(%rbp), %rax
        vmovsd  %xmm5, (%rax,%r14,8)
        leaq    S_QM(%rbp), %rax
        vmovsd  %xmm12, (%rax,%r14,8)

        incq    %r14
        jmp     .Lrec_loop
.Lrec_done:
        /* floors */
        leaq    S_QP(%rbp), %rax
        vmovsd  S_SDENS(%rbp), %xmm0
        vmovsd  (%rax), %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm2               /* NOTE careful with NaN: use compare */
        vcomisd %xmm1, %xmm0
        jbe     1f
        vmovsd  %xmm0, (%rax)
1:      vmovsd  S_SPRES(%rbp), %xmm0
        vmovsd  32(%rax), %xmm1
        vcomisd %xmm1, %xmm0
        jbe     2f
        vmovsd  %xmm0, 32(%rax)
2:
        leaq    S_QM(%rbp), %rax
        vmovsd  S_SDENS(%rbp), %xmm0
        vmovsd  (%rax), %xmm1
        vcomisd %xmm1, %xmm0
        jbe     3f
        vmovsd  %xmm0, (%rax)
3:      vmovsd  S_SPRES(%rbp), %xmm0
        vmovsd  32(%rax), %xmm1
        vcomisd %xmm1, %xmm0
        jbe     4f
        vmovsd  %xmm0, 32(%rax)
4:

        /* ---------- if (c >= 0) do riemann + viscosity ---------- */
        movq    S_C(%rbp), %rax
        testq   %rax, %rax
        js      .Lskip_face

        /* hll = hybrid && (shock[c] || shock[c+1]) */
        xorq    %r15, %r15
        movq    S_HYBRID(%rbp), %rcx
        testq   %rcx, %rcx
        jz      .Lhll_set
        movq    S_SHOCK(%rbp), %rdx
        movq    S_C(%rbp), %rax
        movq    (%rdx,%rax,8), %rcx
        testq   %rcx, %rcx
        jnz     .Lhll_one
        movq    8(%rdx,%rax,8), %rcx
        testq   %rcx, %rcx
        jz      .Lhll_set
.Lhll_one:
        movq    $1, %r15
.Lhll_set:
        movq    %r15, S_HLL(%rbp)

        /* F = flux + 5*c */
        movq    S_C(%rbp), %rax
        leaq    (%rax,%rax,4), %rax
        shlq    $3, %rax
        addq    S_FLUX(%rbp), %rax
        movq    %rax, S_FPTR(%rbp)

        /* riemann(prevp, qm, hll, tiny, F) */
        leaq    S_PREVP(%rbp), %r12        /* L */
        leaq    S_QM(%rbp), %r13           /* R */
        call_riemann_inline:

        vmovsd  (%r12),   %xmm0            /* rL */
        vmovsd  8(%r12),  %xmm1            /* uL */
        vmovsd  32(%r12), %xmm2            /* pL */
        vmovsd  (%r13),   %xmm3            /* rR */
        vmovsd  8(%r13),  %xmm4            /* uR */
        vmovsd  32(%r13), %xmm5            /* pR */

        /* tiny checks: (x < tiny && x > 0) for rL,rR,pL,pR */
        vmovsd  S_TINY(%rbp), %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7

        vcomisd %xmm0, %xmm6               /* tiny vs rL */
        jbe     .Lchk2
        vcomisd %xmm7, %xmm0               /* rL vs 0 */
        ja      .Lzero_flux
.Lchk2:
        vcomisd %xmm3, %xmm6
        jbe     .Lchk3
        vcomisd %xmm7, %xmm3
        ja      .Lzero_flux
.Lchk3:
        vcomisd %xmm2, %xmm6
        jbe     .Lchk4
        vcomisd %xmm7, %xmm2
        ja      .Lzero_flux
.Lchk4:
        vcomisd %xmm5, %xmm6
        jbe     .Lchk_ok
        vcomisd %xmm7, %xmm5
        ja      .Lzero_flux
.Lchk_ok:
        /* cL = sqrt(gamcL*pL/rL), cR = sqrt(gamcR*pR/rR) */
        vmovsd  40(%r12), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8
        vdivsd  %xmm0, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8        /* cL */
        vmovsd  40(%r13), %xmm9
        vmulsd  %xmm5, %xmm9, %xmm9
        vdivsd  %xmm3, %xmm9, %xmm9
        vsqrtsd %xmm9, %xmm9, %xmm9        /* cR */

        /* SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR) */
        vsubsd  %xmm8, %xmm1, %xmm10
        vsubsd  %xmm9, %xmm4, %xmm11
        vcomisd %xmm10, %xmm11             /* xmm11 vs xmm10 */
        jae     5f
        vmovapd %xmm11, %xmm10
5:      vmovsd  %xmm10, S_SL(%rbp)         /* SL */

        vaddsd  %xmm8, %xmm1, %xmm10
        vaddsd  %xmm9, %xmm4, %xmm11
        vcomisd %xmm11, %xmm10             /* xmm10 vs xmm11 */
        ja      6f
        vmovapd %xmm11, %xmm10
6:      vmovsd  %xmm10, S_SR(%rbp)         /* SR */

        /* UL / FL */
        vmovsd  8(%r12),  %xmm10           /* vx */
        vmovsd  16(%r12), %xmm11           /* vy */
        vmovsd  24(%r12), %xmm12           /* vz */
        vmulsd  %xmm10, %xmm10, %xmm13
        vmulsd  %xmm11, %xmm11, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm12, %xmm12, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13     /* u2L */
        leaq    S_UL(%rbp), %rax
        vmovsd  %xmm0, (%rax)
        vmulsd  %xmm0, %xmm10, %xmm14
        vmovsd  %xmm14, 8(%rax)
        vmulsd  %xmm0, %xmm11, %xmm14
        vmovsd  %xmm14, 16(%rax)
        vmulsd  %xmm0, %xmm12, %xmm14
        vmovsd  %xmm14, 24(%rax)
        vmulsd  .LC_half(%rip), %xmm0, %xmm14
        vmulsd  %xmm13, %xmm14, %xmm14
        vaddsd  48(%r12), %xmm14, %xmm14   /* + RHOE */
        vmovsd  %xmm14, 32(%rax)           /* UL[4] */

        leaq    S_FL(%rbp), %rdx
        vmulsd  %xmm1, %xmm0, %xmm15       /* FL0 = rL*uL */
        vmovsd  %xmm15, (%rdx)
        vmulsd  %xmm1, %xmm15, %xmm13
        vaddsd  %xmm2, %xmm13, %xmm13
        vmovsd  %xmm13, 8(%rdx)
        vmulsd  %xmm11, %xmm15, %xmm13
        vmovsd  %xmm13, 16(%rdx)
        vmulsd  %xmm12, %xmm15, %xmm13
        vmovsd  %xmm13, 24(%rdx)
        vaddsd  %xmm2, %xmm14, %xmm13
        vmulsd  %xmm1, %xmm13, %xmm13
        vmovsd  %xmm13, 32(%rdx)

        /* UR / FR */
        vmovsd  8(%r13),  %xmm10
        vmovsd  16(%r13), %xmm11
        vmovsd  24(%r13), %xmm12
        vmulsd  %xmm10, %xmm10, %xmm13
        vmulsd  %xmm11, %xmm11, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm12, %xmm12, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13     /* u2R */
        leaq    S_UR(%rbp), %rax
        vmovsd  %xmm3, (%rax)
        vmulsd  %xmm3, %xmm10, %xmm14
        vmovsd  %xmm14, 8(%rax)
        vmulsd  %xmm3, %xmm11, %xmm14
        vmovsd  %xmm14, 16(%rax)
        vmulsd  %xmm3, %xmm12, %xmm14
        vmovsd  %xmm14, 24(%rax)
        vmulsd  .LC_half(%rip), %xmm3, %xmm14
        vmulsd  %xmm13, %xmm14, %xmm14
        vaddsd  48(%r13), %xmm14, %xmm14
        vmovsd  %xmm14, 32(%rax)           /* UR[4] */

        leaq    S_FR(%rbp), %rdx
        vmulsd  %xmm4, %xmm3, %xmm15       /* FR0 = rR*uR */
        vmovsd  %xmm15, (%rdx)
        vmulsd  %xmm4, %xmm15, %xmm13
        vaddsd  %xmm5, %xmm13, %xmm13
        vmovsd  %xmm13, 8(%rdx)
        vmulsd  %xmm11, %xmm15, %xmm13
        vmovsd  %xmm13, 16(%rdx)
        vmulsd  %xmm12, %xmm15, %xmm13
        vmovsd  %xmm13, 24(%rdx)
        vaddsd  %xmm5, %xmm14, %xmm13
        vmulsd  %xmm4, %xmm13, %xmm13
        vmovsd  %xmm13, 32(%rdx)

        /* branch on hll */
        movq    S_HLL(%rbp), %rax
        testq   %rax, %rax
        jz      .Lhllc

        /* ---- HLL ---- */
        vxorpd  %xmm7, %xmm7, %xmm7
        vmovsd  S_SL(%rbp), %xmm10
        vcomisd %xmm7, %xmm10
        ja      .Lcopy_FL                  /* SL > 0 */
        vmovsd  S_SR(%rbp), %xmm11
        vcomisd %xmm11, %xmm7              /* 0 vs SR */
        ja      .Lcopy_FR                  /* SR < 0 */
        /* middle */
        vsubsd  %xmm10, %xmm11, %xmm12     /* SR - SL */
        vmulsd  %xmm10, %xmm11, %xmm13     /* SR*SL */
        leaq    S_FL(%rbp), %rax
        leaq    S_FR(%rbp), %rdx
        leaq    S_UL(%rbp), %rsi
        leaq    S_UR(%rbp), %rdi
        movq    S_FPTR(%rbp), %r8
        xorq    %rcx, %rcx
.Lhll_mid:
        vmovsd  (%rax,%rcx,8), %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0       /* SR*FL */
        vmovsd  (%rdx,%rcx,8), %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1       /* SL*FR */
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rdi,%rcx,8), %xmm1
        vsubsd  (%rsi,%rcx,8), %xmm1, %xmm1
        vmulsd  %xmm13, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm12, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lhll_mid
        jmp     .Lriemann_done

.Lhllc:
        /* if (SL >= 0) -> FL */
        vxorpd  %xmm7, %xmm7, %xmm7
        vmovsd  S_SL(%rbp), %xmm10
        vcomisd %xmm7, %xmm10
        jae     .Lcopy_FL

        /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
         *      / (rR*(SR-uR) - rL*(SL-uL))  */
        vmovsd  S_SR(%rbp), %xmm11
        vsubsd  %xmm4, %xmm11, %xmm12      /* nR = SR - uR */
        vsubsd  %xmm1, %xmm10, %xmm13      /* nL = SL - uL */
        vmovsd  %xmm12, S_NR(%rbp)
        vmovsd  %xmm13, S_NL(%rbp)

        vmulsd  %xmm3, %xmm12, %xmm14      /* rR*nR */
        vmulsd  %xmm0, %xmm13, %xmm15      /* rL*nL */
        vmulsd  %xmm4, %xmm14, %xmm6       /* rR*uR*nR */
        vmulsd  %xmm1, %xmm15, %xmm8       /* rL*uL*nL */
        vsubsd  %xmm8, %xmm6, %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6
        vsubsd  %xmm5, %xmm6, %xmm6        /* numerator */
        vsubsd  %xmm15, %xmm14, %xmm9      /* denominator */
        vdivsd  %xmm9, %xmm6, %xmm6        /* qs */
        vmovsd  %xmm6, S_QS(%rbp)

        /* dL = SL - qs, dR = SR - qs */
        vsubsd  %xmm6, %xmm10, %xmm8
        vmovsd  %xmm8, S_DL(%rbp)
        vsubsd  %xmm6, %xmm11, %xmm9
        vmovsd  %xmm9, S_DR(%rbp)

        /* ps = rL*nL*(qs-uL) + pL  = xmm15*(qs-uL)+pL */
        vsubsd  %xmm1, %xmm6, %xmm14
        vmulsd  %xmm15, %xmm14, %xmm14
        vaddsd  %xmm2, %xmm14, %xmm14
        vmovsd  %xmm14, S_PS(%rbp)

        vxorpd  %xmm7, %xmm7, %xmm7
        vcomisd %xmm7, %xmm6               /* qs vs 0 */
        jae     .Lstar_left
        vmovsd  S_SR(%rbp), %xmm11
        vcomisd %xmm7, %xmm11
        jae     .Lstar_right
        jmp     .Lcopy_FR

.Lstar_left:
        /* S = SL; U = UL; FF = FL; n=nL; d=dL; p=pL; u=uL */
        vmovsd  S_SL(%rbp), %xmm10
        vmovsd  %xmm10, S_SVAL(%rbp)
        leaq    S_UL(%rbp), %rax
        movq    %rax, S_UPTR(%rbp)
        leaq    S_FL(%rbp), %rax
        movq    %rax, S_FFPTR(%rbp)
        vmovsd  S_NL(%rbp), %xmm10         /* n */
        vmovsd  S_DL(%rbp), %xmm11         /* d */
        vmovapd %xmm2, %xmm12              /* p = pL */
        vmovapd %xmm1, %xmm13              /* u = uL */
        jmp     .Lstar_common
.Lstar_right:
        vmovsd  S_SR(%rbp), %xmm10
        vmovsd  %xmm10, S_SVAL(%rbp)
        leaq    S_UR(%rbp), %rax
        movq    %rax, S_UPTR(%rbp)
        leaq    S_FR(%rbp), %rax
        movq    %rax, S_FFPTR(%rbp)
        vmovsd  S_NR(%rbp), %xmm10
        vmovsd  S_DR(%rbp), %xmm11
        vmovapd %xmm5, %xmm12              /* pR */
        vmovapd %xmm4, %xmm13              /* uR */
.Lstar_common:
        movq    S_UPTR(%rbp), %rsi
        leaq    S_US(%rbp), %rdi
        vmovsd  S_QS(%rbp), %xmm6
        vdivsd  %xmm11, %xmm10, %xmm14     /* n/d */

        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)              /* US0 */
        vmulsd  %xmm6, %xmm0, %xmm1
        vmovsd  %xmm1, 8(%rdi)             /* US1 = US0*qs */
        vmovsd  16(%rsi), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1
        vmovsd  %xmm1, 16(%rdi)
        vmovsd  24(%rsi), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1
        vmovsd  %xmm1, 24(%rdi)
        vmovsd  32(%rsi), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1       /* U4*n/d */
        vmovsd  S_PS(%rbp), %xmm15
        vmulsd  %xmm6, %xmm15, %xmm15      /* ps*qs */
        vmulsd  %xmm13, %xmm12, %xmm0      /* p*u */
        vsubsd  %xmm0, %xmm15, %xmm15
        vdivsd  %xmm11, %xmm15, %xmm15     /* /d */
        vaddsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, 32(%rdi)

        /* F[v] = FF[v] + S*(US[v]-U[v]) */
        movq    S_FFPTR(%rbp), %rdx
        movq    S_UPTR(%rbp), %rsi
        leaq    S_US(%rbp), %rdi
        movq    S_FPTR(%rbp), %r8
        vmovsd  S_SVAL(%rbp), %xmm10
        xorq    %rcx, %rcx
.Lstar_loop:
        vmovsd  (%rdi,%rcx,8), %xmm0
        vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
        vmulsd  %xmm10, %xmm0, %xmm0
        vaddsd  (%rdx,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lstar_loop
        jmp     .Lriemann_done

.Lcopy_FL:
        leaq    S_FL(%rbp), %rsi
        jmp     .Lcopy5
.Lcopy_FR:
        leaq    S_FR(%rbp), %rsi
.Lcopy5:
        movq    S_FPTR(%rbp), %r8
        xorq    %rcx, %rcx
.Lcopy5_loop:
        vmovsd  (%rsi,%rcx,8), %xmm0
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lcopy5_loop
        jmp     .Lriemann_done

.Lzero_flux:
        movq    S_FPTR(%rbp), %r8
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        vmovsd  %xmm0, 8(%r8)
        vmovsd  %xmm0, 16(%r8)
        vmovsd  %xmm0, 24(%r8)
        vmovsd  %xmm0, 32(%r8)

.Lriemann_done:
        /* ---------- artificial viscosity ---------- */
        /* a = &Q(c-1,0), b = &Q(c,0) */
        movq    S_Q(%rbp), %rsi
        movq    S_C(%rbp), %rax
        imulq   $56, %rax, %rax
        addq    %rax, %rsi                 /* b */
        leaq    -56(%rsi), %rdi            /* a */
        movq    S_FPTR(%rbp), %r8

        /* d = -(b[VELX] - a[VELX]) = a[VELX] - b[VELX] */
        vmovsd  8(%rdi), %xmm0
        vsubsd  8(%rsi), %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0
        ja      7f
        vmovapd %xmm1, %xmm0
7:      vmulsd  S_CVISC(%rbp), %xmm0, %xmm15   /* avisc */

        /* ea */
        vmovsd  8(%rdi), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm3
        vmovsd  16(%rdi), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vmovsd  24(%rdi), %xmm6
        vmulsd  %xmm6, %xmm6, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vmovsd  (%rdi), %xmm7              /* a dens */
        vmulsd  .LC_half(%rip), %xmm7, %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  48(%rdi), %xmm8, %xmm8     /* ea */

        /* eb */
        vmovsd  8(%rsi), %xmm9
        vmulsd  %xmm9, %xmm9, %xmm10
        vmovsd  16(%rsi), %xmm11
        vmulsd  %xmm11, %xmm11, %xmm12
        vaddsd  %xmm12, %xmm10, %xmm10
        vmovsd  24(%rsi), %xmm13
        vmulsd  %xmm13, %xmm13, %xmm12
        vaddsd  %xmm12, %xmm10, %xmm10
        vmovsd  (%rsi), %xmm14             /* b dens */
        vmulsd  .LC_half(%rip), %xmm14, %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1
        vaddsd  48(%rsi), %xmm1, %xmm1     /* eb */

        /* F[0] += avisc*(aD - bD) */
        vsubsd  %xmm14, %xmm7, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  (%r8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        /* F[1] += avisc*(aD*aVX - bD*bVX) */
        vmulsd  %xmm7, %xmm2, %xmm0
        vmulsd  %xmm14, %xmm9, %xmm3
        vsubsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  8(%r8), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r8)
        /* F[2] */
        vmulsd  %xmm7, %xmm4, %xmm0
        vmulsd  %xmm14, %xmm11, %xmm3
        vsubsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  16(%r8), %xmm0, %xmm0
        vmovsd  %xmm0, 16(%r8)
        /* F[3] */
        vmulsd  %xmm7, %xmm6, %xmm0
        vmulsd  %xmm14, %xmm13, %xmm3
        vsubsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  24(%r8), %xmm0, %xmm0
        vmovsd  %xmm0, 24(%r8)
        /* F[4] += avisc*(ea - eb) */
        vsubsd  %xmm1, %xmm8, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  32(%r8), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r8)

.Lskip_face:
        /* prevp = qp */
        leaq    S_QP(%rbp), %rsi
        leaq    S_PREVP(%rbp), %rdi
        vmovupd (%rsi), %ymm0
        vmovupd %ymm0, (%rdi)
        vmovupd 32(%rsi), %xmm1
        vmovupd %xmm1, 32(%rdi)
        vmovsd  48(%rsi), %xmm2
        vmovsd  %xmm2, 48(%rdi)

        incq    S_C(%rbp)
        jmp     .Lloop

.Ldone:
        vzeroupper
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align 32
.LC_absmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align 8
.LC_one:        .double 1.0
.LC_zero:       .double 0.0
.LC_half:       .double 0.5
.LC_quarter:    .double 0.25
.LC_ten:        .double 10.0
.LC_p85:        .double 0.85
.LC_p75:        .double 0.75
.LC_13_12:      .double 1.0833333333333333333333333333333333
.LC_1em99:      .double 1e-99
.LC_1em36:      .double 1e-36
.LC_p1:         .double 0.1
.LC_p6:         .double 0.6
.LC_p3:         .double 0.3
.LC_2_6:        .double 0.33333333333333333333333333333333
.LC_m7_6:       .double -1.1666666666666666666666666666667
.LC_11_6:       .double 1.8333333333333333333333333333333
.LC_m1_6:       .double -0.16666666666666666666666666666667
.LC_5_6:        .double 0.83333333333333333333333333333333
        .section .note.GNU-stack,"",@progbits
