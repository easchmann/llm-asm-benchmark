/* ni_faceflux - x86-64 (SysV) implementation
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * Integer args:  rdi = n, rsi = q, rdx = shock, rcx = hybrid
 * SSE args:      xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 * Stack arg:     8(%rsp) at entry = flux
 *
 * Uses SSE2 scalar double arithmetic only (plus sqrtsd).
 */

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function

/* ---- stack frame layout (relative to %rbp) ----
 *  -8   : n
 *  -16  : q        (pointer to Q(-3,0), i.e. the raw base)
 *  -24  : shock
 *  -32  : hybrid
 *  -40  : flux
 *  -48  : tiny
 *  -56  : smalldens
 *  -64  : smallpres
 *  -72  : cvisc
 *  -80  : c (loop counter)
 *  -88  : qbase  = q + 7*3*8 = pointer to Q(0,0)
 *
 *  -160 : prevp[7]   (56 bytes used)
 *  -224 : qm[7]
 *  -288 : qp[7]
 *  -352 : ul[5]
 *  -416 : ur[5]
 *  -480 : fl[5]
 *  -544 : fr[5]
 *  -608 : us[5]
 *  -672 : scratch (ua[5] / ub[5] for viscosity: ua at -672, ub at -720)
 *  -720 : ub[5]
 *  -728 : saved misc
 *  frame size: 768
 */

#define OFF_N        -8
#define OFF_Q        -16
#define OFF_SHOCK    -24
#define OFF_HYBRID   -32
#define OFF_FLUX     -40
#define OFF_TINY     -48
#define OFF_SDENS    -56
#define OFF_SPRES    -64
#define OFF_CVISC    -72
#define OFF_C        -80
#define OFF_QBASE    -88
#define OFF_F        -96          /* flattening value */
#define OFF_TMP0     -104
#define OFF_TMP1     -112
#define OFF_TMP2     -120
#define OFF_TMP3     -128
#define OFF_PREVP    -160
#define OFF_QM       -224
#define OFF_QP       -288
#define OFF_UL       -352
#define OFF_UR       -416
#define OFF_FL       -480
#define OFF_FR       -544
#define OFF_US       -608
#define OFF_UA       -672
#define OFF_UB       -720

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $784, %rsp

    /* store args */
    movq    %rdi, OFF_N(%rbp)
    movq    %rsi, OFF_Q(%rbp)
    movq    %rdx, OFF_SHOCK(%rbp)
    movq    %rcx, OFF_HYBRID(%rbp)
    movsd   %xmm0, OFF_TINY(%rbp)
    movsd   %xmm1, OFF_SDENS(%rbp)
    movsd   %xmm2, OFF_SPRES(%rbp)
    movsd   %xmm3, OFF_CVISC(%rbp)
    /* flux: first stack argument.  At entry it was at 8(%rsp); after
       pushq %rbp it is at 16(%rbp). */
    movq    16(%rbp), %rax
    movq    %rax, OFF_FLUX(%rbp)

    /* qbase = q + 7*3*8 = q + 168  -> &Q(0,0) */
    movq    %rsi, %rax
    addq    $168, %rax
    movq    %rax, OFF_QBASE(%rbp)

    /* c = -1 */
    movq    $-1, OFF_C(%rbp)

/* ================= main loop over c = -1 .. n ================= */
.Lmain_loop:
    movq    OFF_C(%rbp), %rax
    cmpq    OFF_N(%rbp), %rax
    jg      .Lmain_done

    /* ---- r12 = &Q(c,0) = qbase + 56*c ---- */
    movq    OFF_C(%rbp), %rax
    imulq   $56, %rax, %rax
    addq    OFF_QBASE(%rbp), %rax
    movq    %rax, %r12

    /* ================= flattening(q, c) ================= */
    /* dp  = |Q(c+1,PRES) - Q(c-1,PRES)|      PRES offset = 4*8 = 32 */
    movsd   56+32(%r12), %xmm0
    subsd   -56+32(%r12), %xmm0
    /* abs */
    movsd   .LC_absmask(%rip), %xmm7
    andpd   %xmm7, %xmm0                 /* xmm0 = dp */

    /* dp2 = |Q(c+2,PRES) - Q(c-2,PRES)| */
    movsd   112+32(%r12), %xmm1
    subsd   -112+32(%r12), %xmm1
    andpd   %xmm7, %xmm1                 /* xmm1 = dp2 */

    /* dp2 = dp2 > 1e-99 ? dp2 : 1e-99 */
    movsd   .LC_1em99(%rip), %xmm2
    maxsd   %xmm2, %xmm1                 /* NaN-free; both non-negative */
    /* b = dp / dp2 */
    movapd  %xmm0, %xmm3
    divsd   %xmm1, %xmm3                 /* xmm3 = b */

    /* z = dp / (Q(c,GAMC)*Q(c,PRES))   GAMC offset 5*8=40 */
    movsd   40(%r12), %xmm4
    mulsd   32(%r12), %xmm4
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5                 /* xmm5 = z */

    /* a = (0.85 - b)/0.10 ; a = min(a,1); a = max(a,0) */
    movsd   .LC_0_85(%rip), %xmm6
    subsd   %xmm3, %xmm6
    mulsd   .LC_10(%rip), %xmm6          /* /0.10 == *10 ; exact */
    movsd   .LC_one(%rip), %xmm2
    minsd   %xmm2, %xmm6
    pxor    %xmm1, %xmm1
    maxsd   %xmm1, %xmm6                 /* xmm6 = a */

    /* f = 1.0 */
    movsd   .LC_one(%rip), %xmm7         /* xmm7 = f */

    /* if (Q(c+1,VELX) < Q(c,VELX)) */
    movsd   56+8(%r12), %xmm0
    comisd  8(%r12), %xmm0
    jae     .Lflat_nojump
    /* fz = (0.75 - z)/0.50 ; fz = min(fz,1) ; f = max(a,fz) */
    movsd   .LC_0_75(%rip), %xmm0
    subsd   %xmm5, %xmm0
    addsd   %xmm0, %xmm0                 /* /0.5 == *2 ; exact */
    movsd   .LC_one(%rip), %xmm2
    minsd   %xmm2, %xmm0                 /* fz */
    movapd  %xmm6, %xmm7
    maxsd   %xmm0, %xmm7                 /* f = max(a,fz) */
.Lflat_nojump:
    /* return min(f,1.0) */
    movsd   .LC_one(%rip), %xmm2
    minsd   %xmm2, %xmm7
    movsd   %xmm7, OFF_F(%rbp)

    /* ================= reconstruct ================= */
    /* for v = 0..6 : r13 = v, byte offset = 8*v */
    xorq    %r13, %r13
.Lrec_loop:
    leaq    (%r12,%r13,8), %rbx          /* &Q(c, v) */

    movsd   -112(%rbx), %xmm8            /* s0 = Q(c-2,v) */
    movsd   -56(%rbx),  %xmm9            /* s1 */
    movsd   (%rbx),     %xmm10           /* s2 */
    movsd   56(%rbx),   %xmm11           /* s3 */
    movsd   112(%rbx),  %xmm12           /* s4 */

    /* ---- candidate polynomials ---- */
    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movapd  %xmm8, %xmm0
    addsd   %xmm0, %xmm0                 /* 2*s0 */
    movapd  %xmm9, %xmm1
    mulsd   .LC_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .LC_11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_6(%rip), %xmm0
    movsd   %xmm0, OFF_TMP0(%rbp)        /* cp1 */

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    pxor    %xmm0, %xmm0
    subsd   %xmm9, %xmm0                 /* -s1 */
    movapd  %xmm10, %xmm1
    mulsd   .LC_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm11, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_6(%rip), %xmm0
    movsd   %xmm0, OFF_TMP1(%rbp)        /* cp2 */

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movapd  %xmm10, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm11, %xmm1
    mulsd   .LC_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm12, %xmm0
    divsd   .LC_6(%rip), %xmm0
    movsd   %xmm0, OFF_TMP2(%rbp)        /* cp3 */

    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    pxor    %xmm0, %xmm0
    subsd   %xmm8, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .LC_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm10, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_6(%rip), %xmm0
    movapd  %xmm0, %xmm13                /* cm1 */

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movapd  %xmm9, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .LC_5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm11, %xmm0
    divsd   .LC_6(%rip), %xmm0
    movapd  %xmm0, %xmm14                /* cm2 */

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movapd  %xmm10, %xmm0
    mulsd   .LC_11(%rip), %xmm0
    movapd  %xmm11, %xmm1
    mulsd   .LC_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm12, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_6(%rip), %xmm0
    movapd  %xmm0, %xmm15                /* cm3 */

    /* ---- smoothness indicators ---- */
    /* b1: t = s0 - 2*s1 + s2 ; u = s0 - 4*s1 + 3*s2 */
    movapd  %xmm8, %xmm0
    movapd  %xmm9, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0                /* t */
    mulsd   %xmm0, %xmm0
    mulsd   .LC_13_12(%rip), %xmm0

    movapd  %xmm8, %xmm1
    movapd  %xmm9, %xmm2
    mulsd   .LC_4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movapd  %xmm10, %xmm2
    mulsd   .LC_3(%rip), %xmm2
    addsd   %xmm2, %xmm1                 /* u */
    mulsd   %xmm1, %xmm1
    mulsd   .LC_0_25(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP3(%rbp)        /* b1 */

    /* b2: t = s1 - 2*s2 + s3 ; u = s1 - s3 */
    movapd  %xmm9, %xmm0
    movapd  %xmm10, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .LC_13_12(%rip), %xmm0

    movapd  %xmm9, %xmm1
    subsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_0_25(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2                 /* b2 in xmm2 */

    /* b3: t = s2 - 2*s3 + s4 ; u = 3*s2 - 4*s3 + s4 */
    movapd  %xmm10, %xmm0
    movapd  %xmm11, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .LC_13_12(%rip), %xmm0

    movapd  %xmm10, %xmm1
    mulsd   .LC_3(%rip), %xmm1
    movapd  %xmm11, %xmm3
    mulsd   .LC_4(%rip), %xmm3
    subsd   %xmm3, %xmm1
    addsd   %xmm12, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_0_25(%rip), %xmm1
    addsd   %xmm1, %xmm0                 /* b3 in xmm0 */

    /* tau = |b1 - b3| */
    movsd   OFF_TMP3(%rbp), %xmm1        /* b1 */
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    andpd   .LC_absmask(%rip), %xmm3     /* tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    movsd   .LC_1em36(%rip), %xmm4
    addsd   %xmm4, %xmm1
    movapd  %xmm3, %xmm5
    divsd   %xmm1, %xmm5
    addsd   .LC_one(%rip), %xmm5         /* b1' */

    /* b2 = 1 + tau/(b2+1e-36) */
    addsd   %xmm4, %xmm2
    movapd  %xmm3, %xmm6
    divsd   %xmm2, %xmm6
    addsd   .LC_one(%rip), %xmm6         /* b2' */

    /* b3 = 1 + tau/(b3+1e-36) */
    addsd   %xmm4, %xmm0
    divsd   %xmm0, %xmm3
    addsd   .LC_one(%rip), %xmm3         /* b3' */

    /* ---- plus side: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 ---- */
    movapd  %xmm5, %xmm0
    mulsd   .LC_0_1(%rip), %xmm0         /* w1 */
    movapd  %xmm6, %xmm1
    mulsd   .LC_0_6(%rip), %xmm1         /* w2 */
    movapd  %xmm3, %xmm2
    mulsd   .LC_0_3(%rip), %xmm2         /* w3 */
    movapd  %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm2, %xmm4                 /* sum */

    divsd   %xmm4, %xmm0
    mulsd   OFF_TMP0(%rbp), %xmm0        /* w1/sum*cp1 */
    divsd   %xmm4, %xmm1
    mulsd   OFF_TMP1(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm2
    mulsd   OFF_TMP2(%rbp), %xmm2
    addsd   %xmm2, %xmm0                 /* up */
    movapd  %xmm0, %xmm7                 /* up in xmm7 */

    /* ---- minus side: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 ---- */
    movapd  %xmm5, %xmm0
    mulsd   .LC_0_3(%rip), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   .LC_0_6(%rip), %xmm1
    movapd  %xmm3, %xmm2
    mulsd   .LC_0_1(%rip), %xmm2
    movapd  %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm2, %xmm4                 /* sum */

    divsd   %xmm4, %xmm0
    mulsd   %xmm13, %xmm0                /* *cm1 */
    divsd   %xmm4, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2, %xmm0                 /* um in xmm0 */

    /* um = f*um + (1-f)*s2 ; up = f*up + (1-f)*s2 */
    movsd   OFF_F(%rbp), %xmm1           /* f */
    movsd   .LC_one(%rip), %xmm2
    subsd   %xmm1, %xmm2                 /* 1-f */
    movapd  %xmm10, %xmm3
    mulsd   %xmm2, %xmm3                 /* (1-f)*s2 */

    mulsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0                 /* um */
    mulsd   %xmm1, %xmm7
    addsd   %xmm3, %xmm7                 /* up */

    /* if ((up - s2)*(s2 - um) <= 0) { um = s2; up = s2; } */
    movapd  %xmm7, %xmm4
    subsd   %xmm10, %xmm4
    movapd  %xmm10, %xmm5
    subsd   %xmm0, %xmm5
    mulsd   %xmm5, %xmm4
    pxor    %xmm6, %xmm6
    comisd  %xmm6, %xmm4                 /* compare product with 0 */
    ja      .Lrec_keep
    /* product <= 0, or unordered -> treat like <= (NaN won't occur) */
    movapd  %xmm10, %xmm0
    movapd  %xmm10, %xmm7
.Lrec_keep:
    /* qm[v] = um ; qp[v] = up */
    leaq    OFF_QM(%rbp), %rax
    movsd   %xmm0, (%rax,%r13,8)
    leaq    OFF_QP(%rbp), %rax
    movsd   %xmm7, (%rax,%r13,8)

    incq    %r13
    cmpq    $7, %r13
    jl      .Lrec_loop

    /* floors */
    leaq    OFF_QM(%rbp), %rax
    movsd   OFF_SDENS(%rbp), %xmm0
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lfl1
    movsd   %xmm0, (%rax)
.Lfl1:
    movsd   OFF_SPRES(%rbp), %xmm0
    movsd   32(%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lfl2
    movsd   %xmm0, 32(%rax)
.Lfl2:
    leaq    OFF_QP(%rbp), %rax
    movsd   OFF_SDENS(%rbp), %xmm0
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lfl3
    movsd   %xmm0, (%rax)
.Lfl3:
    movsd   OFF_SPRES(%rbp), %xmm0
    movsd   32(%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lfl4
    movsd   %xmm0, 32(%rax)
.Lfl4:

    /* ================= if (c >= 0) do riemann ================= */
    movq    OFF_C(%rbp), %rax
    testq   %rax, %rax
    js      .Lskip_flux

    /* F = flux + 5*c  (in %r14) */
    movq    OFF_C(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    OFF_FLUX(%rbp), %rax
    movq    %rax, %r14

    /* hll = hybrid && (shock[c] || shock[c+1]) -> %r15 */
    xorq    %r15, %r15
    movq    OFF_HYBRID(%rbp), %rax
    testq   %rax, %rax
    je      .Lhll_done
    movq    OFF_SHOCK(%rbp), %rbx
    movq    OFF_C(%rbp), %rax
    movq    (%rbx,%rax,8), %rcx
    testq   %rcx, %rcx
    jne     .Lhll_set
    movq    8(%rbx,%rax,8), %rcx
    testq   %rcx, %rcx
    je      .Lhll_done
.Lhll_set:
    movq    $1, %r15
.Lhll_done:

    /* L = prevp (rbx), R = qm (r10-ish). Use registers:
       %rbx = L pointer, %r9 = R pointer */
    leaq    OFF_PREVP(%rbp), %rbx
    leaq    OFF_QM(%rbp), %r9

    /* ---- m = min(L[DENS],R[DENS],L[PRES],R[PRES]) ---- */
    movsd   (%rbx), %xmm0
    movsd   (%r9), %xmm1
    minsd   %xmm1, %xmm0
    movsd   32(%rbx), %xmm1
    minsd   %xmm1, %xmm0
    movsd   32(%r9), %xmm1
    minsd   %xmm1, %xmm0
    /* if (m < tiny) -> zero flux */
    movsd   OFF_TINY(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lriem_ok
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)
    jmp     .Lvisc

.Lriem_ok:
    /* al = sqrt(L[GAMC]*L[PRES]/L[DENS]) */
    movsd   40(%rbx), %xmm0
    mulsd   32(%rbx), %xmm0
    divsd   (%rbx), %xmm0
    sqrtsd  %xmm0, %xmm0                 /* al */
    /* ar */
    movsd   40(%r9), %xmm1
    mulsd   32(%r9), %xmm1
    divsd   (%r9), %xmm1
    sqrtsd  %xmm1, %xmm1                 /* ar */

    /* sl = min(L.vx - al, R.vx - ar) */
    movsd   8(%rbx), %xmm2
    subsd   %xmm0, %xmm2
    movsd   8(%r9), %xmm3
    subsd   %xmm1, %xmm3
    minsd   %xmm3, %xmm2                 /* sl */
    /* sr = max(L.vx + al, R.vx + ar) */
    movsd   8(%rbx), %xmm4
    addsd   %xmm0, %xmm4
    movsd   8(%r9), %xmm5
    addsd   %xmm1, %xmm5
    maxsd   %xmm5, %xmm4                 /* sr */

    /* save sl, sr */
    movsd   %xmm2, OFF_TMP0(%rbp)        /* sl */
    movsd   %xmm4, OFF_TMP1(%rbp)        /* sr */

    /* ---- cons(L, ul) ---- */
    movq    %rbx, %rsi
    leaq    OFF_UL(%rbp), %rdi
    call_cons_L:
    movsd   (%rsi), %xmm0                /* d */
    movsd   %xmm0, (%rdi)
    movsd   8(%rsi), %xmm1               /* vx */
    movsd   16(%rsi), %xmm2              /* vy */
    movsd   24(%rsi), %xmm3              /* vz */
    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, 8(%rdi)
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    movsd   %xmm4, 16(%rdi)
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 24(%rdi)
    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   .LC_0_5(%rip), %xmm4
    addsd   48(%rsi), %xmm4              /* + RHOE */
    movsd   %xmm4, 32(%rdi)

    /* ---- cons(R, ur) ---- */
    movq    %r9, %rsi
    leaq    OFF_UR(%rbp), %rdi
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, 8(%rdi)
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    movsd   %xmm4, 16(%rdi)
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 24(%rdi)
    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   .LC_0_5(%rip), %xmm4
    addsd   48(%rsi), %xmm4
    movsd   %xmm4, 32(%rdi)

    /* ---- phys(L, ul, fl) ---- */
    leaq    OFF_UL(%rbp), %rsi
    leaq    OFF_FL(%rbp), %rdi
    movsd   8(%rbx), %xmm0               /* un = L[VELX] */
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi)
    movsd   8(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rbx), %xmm1              /* + PRES */
    movsd   %xmm1, 8(%rdi)
    movsd   16(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rdi)
    movsd   24(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rdi)
    movsd   32(%rsi), %xmm1
    addsd   32(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rdi)

    /* ---- phys(R, ur, fr) ---- */
    leaq    OFF_UR(%rbp), %rsi
    leaq    OFF_FR(%rbp), %rdi
    movsd   8(%r9), %xmm0
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi)
    movsd   8(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%r9), %xmm1
    movsd   %xmm1, 8(%rdi)
    movsd   16(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rdi)
    movsd   24(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rdi)
    movsd   32(%rsi), %xmm1
    addsd   32(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rdi)

    /* ---- branch on hll ---- */
    testq   %r15, %r15
    je      .Lhllc

/* ============ HLL path ============ */
    pxor    %xmm7, %xmm7
    movsd   OFF_TMP0(%rbp), %xmm2        /* sl */
    comisd  %xmm7, %xmm2
    ja      .Lcopy_fl                    /* sl > 0 */
    movsd   OFF_TMP1(%rbp), %xmm4        /* sr */
    comisd  %xmm7, %xmm4
    jb      .Lcopy_fr                    /* sr < 0 */
    /* F[v] = (sr*fl - sl*fr + sr*sl*(ur-ul)) / (sr-sl) */
    movapd  %xmm4, %xmm5
    subsd   %xmm2, %xmm5                 /* sr - sl */
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6                 /* sr*sl */
    xorq    %rax, %rax
.Lhll_v:
    leaq    OFF_FL(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm0
    mulsd   %xmm4, %xmm0                 /* sr*fl */
    leaq    OFF_FR(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm1
    mulsd   %xmm2, %xmm1                 /* sl*fr */
    subsd   %xmm1, %xmm0
    leaq    OFF_UR(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm1
    leaq    OFF_UL(%rbp), %rcx
    subsd   (%rcx,%rax,8), %xmm1         /* ur - ul */
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lhll_v
    jmp     .Lvisc

.Lcopy_fl:
    leaq    OFF_FL(%rbp), %rcx
    movsd   (%rcx), %xmm0
    movsd   %xmm0, (%r14)
    movsd   8(%rcx), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   16(%rcx), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   24(%rcx), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   32(%rcx), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lvisc

.Lcopy_fr:
    leaq    OFF_FR(%rbp), %rcx
    movsd   (%rcx), %xmm0
    movsd   %xmm0, (%r14)
    movsd   8(%rcx), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   16(%rcx), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   24(%rcx), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   32(%rcx), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lvisc

/* ============ HLLC path ============ */
.Lhllc:
    pxor    %xmm7, %xmm7
    movsd   OFF_TMP0(%rbp), %xmm2        /* sl */
    comisd  %xmm7, %xmm2
    jae     .Lcopy_fl                    /* sl >= 0 */
    movsd   OFF_TMP1(%rbp), %xmm4        /* sr */
    comisd  %xmm7, %xmm4
    jb      .Lcopy_fr                    /* sr < 0 */

    /* lm = L[DENS]*(sl - L[VELX]) */
    movapd  %xmm2, %xmm0
    subsd   8(%rbx), %xmm0
    mulsd   (%rbx), %xmm0                /* lm */
    /* rm = R[DENS]*(sr - R[VELX]) */
    movapd  %xmm4, %xmm1
    subsd   8(%r9), %xmm1
    mulsd   (%r9), %xmm1                 /* rm */

    /* contact = (rm*R.vx - lm*L.vx + L.P - R.P) / (rm - lm) */
    movapd  %xmm1, %xmm5
    mulsd   8(%r9), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   8(%rbx), %xmm6
    subsd   %xmm6, %xmm5
    addsd   32(%rbx), %xmm5
    subsd   32(%r9), %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm0, %xmm6                 /* rm - lm */
    divsd   %xmm6, %xmm5                 /* contact */

    /* pstar = lm*(contact - L.vx) + L.P */
    movapd  %xmm5, %xmm6
    subsd   8(%rbx), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   32(%rbx), %xmm6              /* pstar */

    /* save contact, pstar */
    movsd   %xmm5, OFF_TMP2(%rbp)        /* contact */
    movsd   %xmm6, OFF_TMP3(%rbp)        /* pstar */

    pxor    %xmm7, %xmm7
    comisd  %xmm7, %xmm5
    jb      .Lhllc_right

    /* ---- left star state: star(L, ul, sl, contact, pstar, us) ---- */
    /* %rsi = L = rbx, %rdi = ul, bound = sl (xmm2) */
    movq    %rbx, %rsi
    leaq    OFF_UL(%rbp), %rdi
    movapd  %xmm2, %xmm8                 /* bound = sl */
    jmp     .Lstar_common

.Lhllc_right:
    movq    %r9, %rsi
    leaq    OFF_UR(%rbp), %rdi
    movapd  %xmm4, %xmm8                 /* bound = sr */

.Lstar_common:
    /* numer = bound - q[VELX]; denom = bound - contact */
    movsd   OFF_TMP2(%rbp), %xmm5        /* contact */
    movsd   OFF_TMP3(%rbp), %xmm6        /* pstar */
    movapd  %xmm8, %xmm9
    subsd   8(%rsi), %xmm9               /* numer */
    movapd  %xmm8, %xmm10
    subsd   %xmm5, %xmm10                /* denom */

    leaq    OFF_US(%rbp), %rcx
    /* us[0] = q[DENS]*numer/denom */
    movsd   (%rsi), %xmm0
    mulsd   %xmm9, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, (%rcx)
    /* us[1] = us[0]*contact */
    movapd  %xmm0, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 8(%rcx)
    /* us[2] = u[2]*numer/denom */
    movsd   16(%rdi), %xmm1
    mulsd   %xmm9, %xmm1
    divsd   %xmm10, %xmm1
    movsd   %xmm1, 16(%rcx)
    /* us[3] = u[3]*numer/denom */
    movsd   24(%rdi), %xmm1
    mulsd   %xmm9, %xmm1
    divsd   %xmm10, %xmm1
    movsd   %xmm1, 24(%rcx)
    /* us[4] = (u[4]*numer + pstar*contact - q[PRES]*q[VELX]) / denom */
    movsd   32(%rdi), %xmm1
    mulsd   %xmm9, %xmm1
    movapd  %xmm6, %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    movsd   32(%rsi), %xmm2
    mulsd   8(%rsi), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm10, %xmm1
    movsd   %xmm1, 32(%rcx)

    /* F[v] = f?[v] + bound*(us[v] - u?[v])
       where f? = fl if left (rdi==&ul) else fr.  Determine side via %xmm8
       no -- use a flag: compare rdi against &ul. */
    leaq    OFF_UL(%rbp), %rax
    cmpq    %rax, %rdi
    jne     .Lstar_use_fr
    leaq    OFF_FL(%rbp), %rdx
    jmp     .Lstar_acc
.Lstar_use_fr:
    leaq    OFF_FR(%rbp), %rdx
.Lstar_acc:
    xorq    %rax, %rax
.Lstar_loop:
    movsd   (%rcx,%rax,8), %xmm0         /* us[v] */
    subsd   (%rdi,%rax,8), %xmm0         /* - u[v] */
    mulsd   %xmm8, %xmm0                 /* * bound */
    addsd   (%rdx,%rax,8), %xmm0         /* + f[v] */
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lstar_loop

/* ================= artificial viscosity ================= */
.Lvisc:
    movsd   OFF_CVISC(%rbp), %xmm0
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lvisc_do
    je      .Lskip_flux
.Lvisc_do:
    /* a = &Q(c-1,0) = r12 - 56 ; b = &Q(c,0) = r12 */
    leaq    -56(%r12), %rsi              /* a */
    movq    %r12, %rdi                   /* b */

    /* d = a[VELX] - b[VELX]; nu = cvisc * max(d,0) */
    movsd   8(%rsi), %xmm2
    subsd   8(%rdi), %xmm2
    pxor    %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2                 /* nu */

    /* cons(a, ua) */
    leaq    OFF_UA(%rbp), %rcx
    movsd   (%rsi), %xmm4
    movsd   %xmm4, (%rcx)
    movsd   8(%rsi), %xmm5
    movsd   16(%rsi), %xmm6
    movsd   24(%rsi), %xmm7
    movapd  %xmm4, %xmm8
    mulsd   %xmm5, %xmm8
    movsd   %xmm8, 8(%rcx)
    movapd  %xmm4, %xmm8
    mulsd   %xmm6, %xmm8
    movsd   %xmm8, 16(%rcx)
    movapd  %xmm4, %xmm8
    mulsd   %xmm7, %xmm8
    movsd   %xmm8, 24(%rcx)
    movapd  %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    movapd  %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm7, %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm4, %xmm8
    mulsd   .LC_0_5(%rip), %xmm8
    addsd   48(%rsi), %xmm8
    movsd   %xmm8, 32(%rcx)

    /* cons(b, ub) */
    leaq    OFF_UB(%rbp), %rdx
    movsd   (%rdi), %xmm4
    movsd   %xmm4, (%rdx)
    movsd   8(%rdi), %xmm5
    movsd   16(%rdi), %xmm6
    movsd   24(%rdi), %xmm7
    movapd  %xmm4, %xmm8
    mulsd   %xmm5, %xmm8
    movsd   %xmm8, 8(%rdx)
    movapd  %xmm4, %xmm8
    mulsd   %xmm6, %xmm8
    movsd   %xmm8, 16(%rdx)
    movapd  %xmm4, %xmm8
    mulsd   %xmm7, %xmm8
    movsd   %xmm8, 24(%rdx)
    movapd  %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    movapd  %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm7, %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm4, %xmm8
    mulsd   .LC_0_5(%rip), %xmm8
    addsd   48(%rdi), %xmm8
    movsd   %xmm8, 32(%rdx)

    /* F[v] += nu*(ua[v] - ub[v]) */
    xorq    %rax, %rax
.Lvisc_loop:
    movsd   (%rcx,%rax,8), %xmm0
    subsd   (%rdx,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%r14,%rax,8), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jl      .Lvisc_loop

.Lskip_flux:
    /* prevp[v] = qp[v] for v = 0..6 */
    leaq    OFF_QP(%rbp), %rsi
    leaq    OFF_PREVP(%rbp), %rdi
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   8(%rsi), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   16(%rsi), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   24(%rsi), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   32(%rsi), %xmm0
    movsd   %xmm0, 32(%rdi)
    movsd   40(%rsi), %xmm0
    movsd   %xmm0, 40(%rdi)
    movsd   48(%rsi), %xmm0
    movsd   %xmm0, 48(%rdi)

    incq    OFF_C(%rbp)
    jmp     .Lmain_loop

.Lmain_done:
    addq    $784, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC_one:    .double 1.0
.LC_0_5:    .double 0.5
.LC_0_25:   .double 0.25
.LC_3:      .double 3.0
.LC_4:      .double 4.0
.LC_5:      .double 5.0
.LC_6:      .double 6.0
.LC_7:      .double 7.0
.LC_11:     .double 11.0
.LC_10:     .double 10.0
.LC_13_12:  .double 1.0833333333333333333333333333333333
.LC_0_1:    .double 0.1
.LC_0_3:    .double 0.3
.LC_0_6:    .double 0.6
.LC_0_85:   .double 0.85
.LC_0_75:   .double 0.75
.LC_1em99:  .double 1e-99
.LC_1em36:  .double 1e-36

    .section .note.GNU-stack,"",@progbits
