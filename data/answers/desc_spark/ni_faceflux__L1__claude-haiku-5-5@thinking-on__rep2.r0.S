/*
 * ni_faceflux - x86-64 System V, GNU as (AT&T syntax)
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * Register use:
 *   rbx = hybrid, rbp = saved stack pointer, r12 = scratch base,
 *   r13 = n, r14 = shock pointer, r15 = flux pointer.
 *   rsi/r9 = running cell pointers, r8/r10 = left/right state pointers,
 *   r11 = loop counters, rdx = component byte offset (0..48).
 */

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function

/* ---- scratch-frame offsets, relative to r12 ---- */
    .equ TINY,      0
    .equ SMALLDENS, 8
    .equ SMALLPRES, 16
    .equ CVISC,     24
    .equ QP,        56
    .equ WR1,       128
    .equ WR2,       136
    .equ WR3,       144
    .equ WL1,       152
    .equ WL2,       160
    .equ WL3,       168
    .equ CL,        200
    .equ CR,        208
    .equ SLm,       216
    .equ SRm,       224
    .equ LM,        232
    .equ RM,        240
    .equ QS,        248
    .equ PS,        256
    .equ SRSL,      264
    .equ DEN,       272
    .equ NU,        280
    .equ UL,        288
    .equ UR,        336
    .equ FL,        384
    .equ FR,        432
    .equ CA,        480
    .equ CB,        528
    .equ US,        576

/* ---- macros ---- */

/* CONS st, dst : dst[0..4] = (rho, rho*u, rho*v, rho*w, 0.5*rho*|v|^2 + re)
   st is a register holding the address of a 7-double state. */
    .macro CONS st, dst
    movsd   0(\st), %xmm0
    movsd   %xmm0, \dst(%r12)
    movsd   8(\st), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, \dst+8(%r12)
    movsd   16(\st), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, \dst+16(%r12)
    movsd   24(\st), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, \dst+24(%r12)
    movsd   8(\st), %xmm4
    mulsd   %xmm4, %xmm4
    movsd   16(\st), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   24(\st), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   k0_5(%rip), %xmm4
    addsd   48(\st), %xmm4
    movsd   %xmm4, \dst+32(%r12)
    .endm

/* FLUXM ub, st, dst : dst[v] = U[v]*u (+p for v=1; (U4+p)*u for v=4) */
    .macro FLUXM ub, st, dst
    movsd   8(\st), %xmm7           /* u_K */
    movsd   32(\st), %xmm6          /* p_K */
    movsd   \ub(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, \dst(%r12)
    movsd   \ub+8(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   %xmm6, %xmm0
    movsd   %xmm0, \dst+8(%r12)
    movsd   \ub+16(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, \dst+16(%r12)
    movsd   \ub+24(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, \dst+24(%r12)
    movsd   \ub+32(%r12), %xmm0
    addsd   %xmm6, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, \dst+32(%r12)
    .endm

/* COPYF src : flux(out) = src[0..4] */
    .macro COPYF src
    movsd   \src(%r12), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   \src+8(%r12), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   \src+16(%r12), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   \src+24(%r12), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   \src+32(%r12), %xmm0
    movsd   %xmm0, 32(%r15)
    .endm

/* HLLV off : hybrid HLL flux component at byte offset off */
    .macro HLLV off
    movsd   SRm(%r12), %xmm0
    mulsd   FL+\off(%r12), %xmm0
    movsd   SLm(%r12), %xmm1
    mulsd   FR+\off(%r12), %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR+\off(%r12), %xmm1
    subsd   UL+\off(%r12), %xmm1
    mulsd   SRSL(%r12), %xmm1
    addsd   %xmm1, %xmm0
    divsd   DEN(%r12), %xmm0
    movsd   %xmm0, \off(%r15)
    .endm

/* HLLCK stp, ub, fb, sm : HLLC flux with chosen state K
   stp = state pointer of K, ub = U_K base, fb = F_K base, sm = S_K */
    .macro HLLCK stp, ub, fb, sm
    movsd   \sm(%r12), %xmm1
    subsd   8(\stp), %xmm1          /* nk = S - u_K */
    movsd   \sm(%r12), %xmm2
    subsd   QS(%r12), %xmm2         /* dk = S - qs  */
    movsd   0(\stp), %xmm3
    mulsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3            /* rho_K*nk/dk */
    movsd   %xmm3, US(%r12)
    movapd  %xmm3, %xmm4
    mulsd   QS(%r12), %xmm4
    movsd   %xmm4, US+8(%r12)
    movsd   \ub+16(%r12), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, US+16(%r12)
    movsd   \ub+24(%r12), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, US+24(%r12)
    movsd   \ub+32(%r12), %xmm4     /* U_K[4]*nk + ps*qs - p_K*u_K, /dk */
    mulsd   %xmm1, %xmm4
    movsd   PS(%r12), %xmm5
    mulsd   QS(%r12), %xmm5
    addsd   %xmm5, %xmm4
    movsd   32(\stp), %xmm5
    mulsd   8(\stp), %xmm5
    subsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, US+32(%r12)
    /* F = F_K + S*(Us - U_K) */
    movsd   US(%r12), %xmm0
    subsd   \ub(%r12), %xmm0
    mulsd   \sm(%r12), %xmm0
    addsd   \fb(%r12), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   US+8(%r12), %xmm0
    subsd   \ub+8(%r12), %xmm0
    mulsd   \sm(%r12), %xmm0
    addsd   \fb+8(%r12), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   US+16(%r12), %xmm0
    subsd   \ub+16(%r12), %xmm0
    mulsd   \sm(%r12), %xmm0
    addsd   \fb+16(%r12), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   US+24(%r12), %xmm0
    subsd   \ub+24(%r12), %xmm0
    mulsd   \sm(%r12), %xmm0
    addsd   \fb+24(%r12), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   US+32(%r12), %xmm0
    subsd   \ub+32(%r12), %xmm0
    mulsd   \sm(%r12), %xmm0
    addsd   \fb+32(%r12), %xmm0
    movsd   %xmm0, 32(%r15)
    .endm

/* ================================================================ */

ni_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp              /* saved stack pointer */
    movq    %rcx, %rbx              /* hybrid */
    movq    %rdx, %r14              /* shock */
    movq    %r8,  %r15              /* flux */
    movq    %rdi, %r13              /* n */

    /* allocate scratch: 1024 header + 120*(n+2) bytes */
    leaq    2(%r13), %rax           /* n+2 */
    imulq   $120, %rax, %rdx
    addq    $1039, %rdx
    andq    $-16, %rdx
    subq    %rdx, %rsp
    movq    %rsp, %r12

    movsd   %xmm0, TINY(%r12)
    movsd   %xmm1, SMALLDENS(%r12)
    movsd   %xmm2, SMALLPRES(%r12)
    movsd   %xmm3, CVISC(%r12)
    movq    %rsi, QP(%r12)

    leaq    1024(%r12), %r9             /* flat[]           */
    leaq    1024(%r12,%rax,8), %r8      /* left[]  (Lbase)  */
    imulq   $56, %rax, %rdx
    leaq    (%r8,%rdx,1), %r10          /* right[] (Rbase)  */
    leaq    2(%r13), %r11               /* slots = n+2      */

    /* ---------- phase 1: flattening, reconstruction ----------
       slot s = c+1 for cell c = -1..n; rsi = &q[cell c-2] = q + 56*s */
.Lslot:
    /* flattening coefficient */
    movsd   200(%rsi), %xmm0            /* p[c+1] */
    subsd   88(%rsi), %xmm0             /* - p[c-1] */
    movq    %xmm0, %rax
    btrq    $63, %rax
    movq    %rax, %xmm0                 /* d1 */
    movsd   256(%rsi), %xmm1            /* p[c+2] */
    subsd   32(%rsi), %xmm1             /* - p[c-2] */
    movq    %xmm1, %rax
    btrq    $63, %rax
    movq    %rax, %xmm1                 /* d2 */
    maxsd   keps99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                /* b = d1/max(d2,1e-99) */
    movsd   152(%rsi), %xmm3            /* gamma[c] */
    mulsd   144(%rsi), %xmm3            /* * p[c] */
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4                /* z = d1/(gamma*p) */
    movsd   k0_85(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   k0_10(%rip), %xmm5
    minsd   kone(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm5, %xmm6                /* a */
    movsd   kone(%rip), %xmm7           /* g = 1 */
    movsd   176(%rsi), %xmm8            /* u[c+1] */
    ucomisd 120(%rsi), %xmm8            /* vs u[c] */
    jae     .Lflat_done                 /* skip unless u[c+1] < u[c] */
    movsd   k0_75(%rip), %xmm9
    subsd   %xmm4, %xmm9
    divsd   k0_50(%rip), %xmm9
    minsd   kone(%rip), %xmm9
    movapd  %xmm6, %xmm7
    maxsd   %xmm9, %xmm7                /* g = max(a, min(1,(0.75-z)/0.5)) */
.Lflat_done:
    minsd   kone(%rip), %xmm7
    movsd   %xmm7, (%r9)                /* flat[s] */

    /* reconstruction for k = 0..6 (rdx = 8k) */
    xorl    %edx, %edx
.Lk:
    /* R1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd   (%rsi,%rdx,1), %xmm0
    mulsd   k2(%rip), %xmm0
    movsd   56(%rsi,%rdx,1), %xmm1
    mulsd   k7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   112(%rsi,%rdx,1), %xmm1
    mulsd   k11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   k6(%rip), %xmm0
    movsd   %xmm0, WR1(%r12)

    /* R2 = (5 s2 + 2 s3 - s1)/6 */
    movsd   112(%rsi,%rdx,1), %xmm0
    mulsd   k5(%rip), %xmm0
    movsd   168(%rsi,%rdx,1), %xmm1
    mulsd   k2(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rsi,%rdx,1), %xmm1
    subsd   %xmm1, %xmm0
    divsd   k6(%rip), %xmm0
    movsd   %xmm0, WR2(%r12)

    /* R3 = (2 s2 + 5 s3 - s4)/6 */
    movsd   112(%rsi,%rdx,1), %xmm0
    mulsd   k2(%rip), %xmm0
    movsd   168(%rsi,%rdx,1), %xmm1
    mulsd   k5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   224(%rsi,%rdx,1), %xmm1
    subsd   %xmm1, %xmm0
    divsd   k6(%rip), %xmm0
    movsd   %xmm0, WR3(%r12)

    /* L1 = (5 s1 + 2 s2 - s0)/6 */
    movsd   56(%rsi,%rdx,1), %xmm0
    mulsd   k5(%rip), %xmm0
    movsd   112(%rsi,%rdx,1), %xmm1
    mulsd   k2(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rsi,%rdx,1), %xmm1
    subsd   %xmm1, %xmm0
    divsd   k6(%rip), %xmm0
    movsd   %xmm0, WL1(%r12)

    /* L2 = (2 s1 + 5 s2 - s3)/6 */
    movsd   56(%rsi,%rdx,1), %xmm0
    mulsd   k2(%rip), %xmm0
    movsd   112(%rsi,%rdx,1), %xmm1
    mulsd   k5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   168(%rsi,%rdx,1), %xmm1
    subsd   %xmm1, %xmm0
    divsd   k6(%rip), %xmm0
    movsd   %xmm0, WL2(%r12)

    /* L3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd   112(%rsi,%rdx,1), %xmm0
    mulsd   k11(%rip), %xmm0
    movsd   168(%rsi,%rdx,1), %xmm1
    mulsd   k7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   224(%rsi,%rdx,1), %xmm1
    mulsd   k2(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   k6(%rip), %xmm0
    movsd   %xmm0, WL3(%r12)

    /* b1 -> xmm13 */
    movsd   (%rsi,%rdx,1), %xmm0
    movsd   56(%rsi,%rdx,1), %xmm1
    mulsd   k2(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   112(%rsi,%rdx,1), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   k13_12(%rip), %xmm0
    movsd   (%rsi,%rdx,1), %xmm1
    movsd   56(%rsi,%rdx,1), %xmm2
    mulsd   k4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   112(%rsi,%rdx,1), %xmm2
    mulsd   k3(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   k0_25(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm13

    /* b2 -> xmm14 */
    movsd   56(%rsi,%rdx,1), %xmm0
    movsd   112(%rsi,%rdx,1), %xmm1
    mulsd   k2(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   168(%rsi,%rdx,1), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   k13_12(%rip), %xmm0
    movsd   56(%rsi,%rdx,1), %xmm1
    subsd   168(%rsi,%rdx,1), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   k0_25(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm14

    /* b3 -> xmm15 */
    movsd   112(%rsi,%rdx,1), %xmm0
    movsd   168(%rsi,%rdx,1), %xmm1
    mulsd   k2(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   224(%rsi,%rdx,1), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   k13_12(%rip), %xmm0
    movsd   112(%rsi,%rdx,1), %xmm1
    mulsd   k3(%rip), %xmm1
    movsd   168(%rsi,%rdx,1), %xmm2
    mulsd   k4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   224(%rsi,%rdx,1), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   k0_25(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm15

    /* tau = |b1 - b3| -> xmm12 */
    movapd  %xmm13, %xmm12
    subsd   %xmm15, %xmm12
    movq    %xmm12, %rax
    btrq    $63, %rax
    movq    %rax, %xmm12

    /* c1 -> xmm1, c2 -> xmm2, c3 -> xmm3 */
    movapd  %xmm13, %xmm0
    addsd   keps36(%rip), %xmm0
    movapd  %xmm12, %xmm1
    divsd   %xmm0, %xmm1
    addsd   kone(%rip), %xmm1
    movapd  %xmm14, %xmm0
    addsd   keps36(%rip), %xmm0
    movapd  %xmm12, %xmm2
    divsd   %xmm0, %xmm2
    addsd   kone(%rip), %xmm2
    movapd  %xmm15, %xmm0
    addsd   keps36(%rip), %xmm0
    movapd  %xmm12, %xmm3
    divsd   %xmm0, %xmm3
    addsd   kone(%rip), %xmm3

    /* right weights (0.1, 0.6, 0.3)*c, normalised -> xmm4..6 */
    movapd  %xmm1, %xmm4
    mulsd   k0_1(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   k0_6(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   k0_3(%rip), %xmm6
    movapd  %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    divsd   %xmm7, %xmm4
    divsd   %xmm7, %xmm5
    divsd   %xmm7, %xmm6
    /* r = w1*R1 + w2*R2 + w3*R3 -> xmm8 */
    movsd   WR1(%r12), %xmm8
    mulsd   %xmm4, %xmm8
    movsd   WR2(%r12), %xmm9
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm8
    movsd   WR3(%r12), %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm8

    /* left weights (0.3, 0.6, 0.1)*c, normalised -> xmm4..6 */
    movapd  %xmm1, %xmm4
    mulsd   k0_3(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   k0_6(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   k0_1(%rip), %xmm6
    movapd  %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    divsd   %xmm7, %xmm4
    divsd   %xmm7, %xmm5
    divsd   %xmm7, %xmm6
    /* l = w1*L1 + w2*L2 + w3*L3 -> xmm9 */
    movsd   WL1(%r12), %xmm9
    mulsd   %xmm4, %xmm9
    movsd   WL2(%r12), %xmm10
    mulsd   %xmm5, %xmm10
    addsd   %xmm10, %xmm9
    movsd   WL3(%r12), %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9

    /* blend with s2 using flat */
    movsd   (%r9), %xmm10               /* flat */
    movsd   kone(%rip), %xmm11
    subsd   %xmm10, %xmm11              /* 1 - flat */
    movsd   112(%rsi,%rdx,1), %xmm0     /* s2 */
    mulsd   %xmm10, %xmm8
    movapd  %xmm11, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm8                /* r */
    mulsd   %xmm10, %xmm9
    movapd  %xmm11, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm9                /* l */

    /* monotonicity: if (r-s2)*(s2-l) <= 0 then l = r = s2 */
    movapd  %xmm8, %xmm1
    subsd   %xmm0, %xmm1                /* r - s2 */
    movapd  %xmm0, %xmm2
    subsd   %xmm9, %xmm2                /* s2 - l */
    mulsd   %xmm2, %xmm1
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm1
    ja      .Lmono_ok
    movapd  %xmm0, %xmm8
    movapd  %xmm0, %xmm9
.Lmono_ok:
    movsd   %xmm9, (%r8,%rdx,1)        /* left[slot][k]  */
    movsd   %xmm8, (%r10,%rdx,1)       /* right[slot][k] */

    addq    $8, %rdx
    cmpq    $48, %rdx
    jbe     .Lk

    /* clamp rho (k=0) and p (k=4) in both states */
    movsd   (%r8), %xmm0
    maxsd   SMALLDENS(%r12), %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    maxsd   SMALLPRES(%r12), %xmm0
    movsd   %xmm0, 32(%r8)
    movsd   (%r10), %xmm0
    maxsd   SMALLDENS(%r12), %xmm0
    movsd   %xmm0, (%r10)
    movsd   32(%r10), %xmm0
    maxsd   SMALLPRES(%r12), %xmm0
    movsd   %xmm0, 32(%r10)

    /* advance to next slot */
    addq    $56, %rsi
    addq    $8, %r9
    addq    $56, %r8
    addq    $56, %r10
    decq    %r11
    jnz     .Lslot

    /* ---------- phase 2: Riemann fluxes and viscosity ----------
       face f: L = right[f-1] (slot f), R = left[f] (slot f+1)
       shock[f] = cell f-1, shock[f+1] = cell f
       raw A = cell f-1 (q + 56*(f+2)), B = A + 56 */
    leaq    2(%r13), %rax
    leaq    1024(%r12,%rax,8), %rcx     /* left base  */
    imulq   $56, %rax, %rdx
    leaq    (%rcx,%rdx,1), %r8          /* right base = L state of face 0 */
    leaq    56(%rcx), %r10              /* left[0]    = R state of face 0 */
    movq    QP(%r12), %r9
    addq    $112, %r9                   /* raw cell -1 */
    leaq    1(%r13), %r11               /* faces = n+1 */

.Lface:
    /* degenerate: min(rho_L, rho_R, p_L, p_R) < tiny -> F = 0 */
    movsd   TINY(%r12), %xmm0
    movsd   (%r8), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lfdeg
    movsd   (%r10), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lfdeg
    movsd   32(%r8), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lfdeg
    movsd   32(%r10), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lfdeg

    /* sound speeds */
    movsd   40(%r8), %xmm0
    mulsd   32(%r8), %xmm0
    divsd   (%r8), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, CL(%r12)
    movsd   40(%r10), %xmm0
    mulsd   32(%r10), %xmm0
    divsd   (%r10), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, CR(%r12)

    /* SL = min(uL - cL, uR - cR) */
    movsd   8(%r8), %xmm0
    subsd   CL(%r12), %xmm0
    movsd   8(%r10), %xmm1
    subsd   CR(%r12), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, SLm(%r12)

    /* SR = max(uL + cL, uR + cR) */
    movsd   8(%r8), %xmm0
    addsd   CL(%r12), %xmm0
    movsd   8(%r10), %xmm1
    addsd   CR(%r12), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, SRm(%r12)

    /* conserved states and physical fluxes */
    CONS    %r8, UL
    CONS    %r10, UR
    FLUXM   UL, %r8, FL
    FLUXM   UR, %r10, FR

    /* flux selection */
    testq   %rbx, %rbx
    jz      .Lnohyb
    cmpq    $0, (%r14)
    jne     .Lhyb
    cmpq    $0, 8(%r14)
    je      .Lnohyb
.Lhyb:
    xorpd   %xmm1, %xmm1
    movsd   SLm(%r12), %xmm0
    ucomisd %xmm1, %xmm0
    ja      .Lcopy_FL                   /* SL > 0 */
    movsd   SRm(%r12), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lcopy_FR                   /* SR < 0 */
    movsd   SRm(%r12), %xmm0
    mulsd   SLm(%r12), %xmm0
    movsd   %xmm0, SRSL(%r12)
    movsd   SRm(%r12), %xmm0
    subsd   SLm(%r12), %xmm0
    movsd   %xmm0, DEN(%r12)
    HLLV    0
    HLLV    8
    HLLV    16
    HLLV    24
    HLLV    32
    jmp     .Lvisc

.Lnohyb:
    xorpd   %xmm1, %xmm1
    movsd   SLm(%r12), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lcopy_FL                   /* SL >= 0 */
    movsd   SRm(%r12), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lcopy_FR                   /* SR < 0 */

    /* HLLC: lm, rm, qs, ps */
    movsd   SLm(%r12), %xmm0
    subsd   8(%r8), %xmm0
    mulsd   0(%r8), %xmm0
    movsd   %xmm0, LM(%r12)
    movsd   SRm(%r12), %xmm0
    subsd   8(%r10), %xmm0
    mulsd   0(%r10), %xmm0
    movsd   %xmm0, RM(%r12)
    movsd   RM(%r12), %xmm0
    mulsd   8(%r10), %xmm0              /* rm*uR */
    movsd   LM(%r12), %xmm1
    mulsd   8(%r8), %xmm1               /* lm*uL */
    subsd   %xmm1, %xmm0
    addsd   32(%r8), %xmm0              /* + pL */
    subsd   32(%r10), %xmm0             /* - pR */
    movsd   RM(%r12), %xmm1
    subsd   LM(%r12), %xmm1             /* rm - lm */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, QS(%r12)
    movsd   QS(%r12), %xmm0
    subsd   8(%r8), %xmm0               /* qs - uL */
    mulsd   LM(%r12), %xmm0
    addsd   32(%r8), %xmm0              /* ps */
    movsd   %xmm0, PS(%r12)

    /* choose K: qs >= 0 -> L, else R */
    xorpd   %xmm1, %xmm1
    movsd   QS(%r12), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lk_R
    HLLCK   %r8, UL, FL, SLm
    jmp     .Lvisc
.Lk_R:
    HLLCK   %r10, UR, FR, SRm
    jmp     .Lvisc

.Lcopy_FL:
    COPYF   FL
    jmp     .Lvisc
.Lcopy_FR:
    COPYF   FR
    jmp     .Lvisc

.Lfdeg:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

    /* artificial viscosity */
.Lvisc:
    movsd   CVISC(%r12), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lnext
    movsd   8(%r9), %xmm2               /* uA */
    subsd   64(%r9), %xmm2              /* - uB (B = A+56) */
    xorpd   %xmm3, %xmm3
    maxsd   %xmm2, %xmm3                /* max(uA-uB, 0) */
    mulsd   CVISC(%r12), %xmm3
    movsd   %xmm3, NU(%r12)             /* nu */
    CONS    %r9, CA
    leaq    56(%r9), %rax
    CONS    %rax, CB
    movsd   CA(%r12), %xmm0
    subsd   CB(%r12), %xmm0
    mulsd   NU(%r12), %xmm0
    addsd   0(%r15), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   CA+8(%r12), %xmm0
    subsd   CB+8(%r12), %xmm0
    mulsd   NU(%r12), %xmm0
    addsd   8(%r15), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   CA+16(%r12), %xmm0
    subsd   CB+16(%r12), %xmm0
    mulsd   NU(%r12), %xmm0
    addsd   16(%r15), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   CA+24(%r12), %xmm0
    subsd   CB+24(%r12), %xmm0
    mulsd   NU(%r12), %xmm0
    addsd   24(%r15), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   CA+32(%r12), %xmm0
    subsd   CB+32(%r12), %xmm0
    mulsd   NU(%r12), %xmm0
    addsd   32(%r15), %xmm0
    movsd   %xmm0, 32(%r15)

.Lnext:
    addq    $56, %r8
    addq    $56, %r10
    addq    $56, %r9
    addq    $8, %r14
    addq    $40, %r15
    decq    %r11
    jnz     .Lface

    /* ---------- epilogue ---------- */
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   ni_faceflux, .-ni_faceflux

    .section .rodata
    .p2align 3
kone:    .double 1.0
k2:      .double 2.0
k3:      .double 3.0
k4:      .double 4.0
k5:      .double 5.0
k6:      .double 6.0
k7:      .double 7.0
k11:     .double 11.0
k13_12:  .double 1.0833333333333333
k0_25:   .double 0.25
k0_5:    .double 0.5
k0_1:    .double 0.1
k0_3:    .double 0.3
k0_6:    .double 0.6
k0_85:   .double 0.85
k0_10:   .double 0.10
k0_75:   .double 0.75
k0_50:   .double 0.50
keps36:  .double 1e-36
keps99:  .double 1e-99

    .section .note.GNU-stack,"",@progbits
