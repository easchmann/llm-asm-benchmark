/* spark_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Registers on entry:
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *   stack: flux at 8(%rsp)
 *
 * Strategy: scalar double arithmetic (SSE2), straightforward.
 * For each cell c in -1..n we compute flattening coefficient and the
 * 7-variable left/right reconstructed states.  We keep a rolling buffer:
 * for face f we need right-state of cell f-1 and left-state of cell f.
 * We allocate a temporary scratch area on the stack holding the previous
 * cell's right state (7 doubles) and compute the current cell fresh.
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---- stack frame layout (relative to %rbp) ----
 *  -8   : n
 *  -16  : q
 *  -24  : shock
 *  -32  : hybrid
 *  -40  : flux
 *  -48  : tiny
 *  -56  : smalldens
 *  -64  : smallpres
 *  -72  : cvisc
 *  -80  : current cell index c
 *  -88  : saved face loop counter / scratch
 *  -96  : scratch
 * -104  : scratch2
 * -112  : scratch3
 * -176  : prevR[7]   (right-face state of cell c-1)  (56 bytes, -176..-121)
 * -240  : curR[7]    (right-face state of cell c)
 * -304  : curL[7]    (left-face state of cell c)
 * -368  : s[5] scratch for reconstruction (5 doubles) + pad
 * -432  : flat work
 */

#define V_N      -8
#define V_Q      -16
#define V_SHOCK  -24
#define V_HYB    -32
#define V_FLUX   -40
#define V_TINY   -48
#define V_SDENS  -56
#define V_SPRES  -64
#define V_CVISC  -72
#define V_C      -80
#define V_T0     -88
#define V_T1     -96
#define V_T2     -104
#define V_T3     -112
#define PREVR    -176
#define CURR     -240
#define CURL     -304
#define SBUF     -368
#define WBUF     -432
#define LS       -496
#define RS       -560
#define CONSL    -624
#define CONSR    -688
#define FLXL     -752
#define FLXR     -816
#define STAR     -880
#define V_T4     -888
#define V_T5     -896
#define V_T6     -904
#define V_T7     -912

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp

    movq    %rdi, V_N(%rbp)
    movq    %rsi, V_Q(%rbp)
    movq    %rdx, V_SHOCK(%rbp)
    movq    %rcx, V_HYB(%rbp)
    movsd   %xmm0, V_TINY(%rbp)
    movsd   %xmm1, V_SDENS(%rbp)
    movsd   %xmm2, V_SPRES(%rbp)
    movsd   %xmm3, V_CVISC(%rbp)
    movq    16(%rbp), %rax          /* flux (after push rbp, ret at 8) */
    movq    %rax, V_FLUX(%rbp)

/* ========== main loop over cells c = -1 .. n ==========
 * For c = -1 we only fill prevR (no face emitted).
 * For c >= 0 we compute curL/curR and emit face c using prevR and curL,
 * then prevR <- curR.
 */
    movq    $-1, V_C(%rbp)

.Lcell_loop:
    movq    V_C(%rbp), %rbx         /* c */

    /* ---------- Step 1: flattening coefficient for cell c ---------- */
    call    .Lflatten               /* result in xmm15 -> store */
    movsd   %xmm15, V_T0(%rbp)      /* flat coefficient */

    /* ---------- Step 2: reconstruction, 7 variables ---------- */
    xorq    %r12, %r12              /* variable index v */
.Lvar_loop:
    /* load s0..s4 = q[7*(c-2+4)+v] .. q[7*(c+2+4)+v] */
    movq    V_Q(%rbp), %rsi
    movq    %rbx, %rax
    addq    $2, %rax                /* c-2+4 */
    imulq   $7, %rax, %rax
    addq    %r12, %rax
    leaq    (%rsi,%rax,8), %r13     /* &s0 */
    movsd   0(%r13), %xmm0          /* s0 */
    movsd   56(%r13), %xmm1         /* s1 */
    movsd   112(%r13), %xmm2        /* s2 */
    movsd   168(%r13), %xmm3        /* s3 */
    movsd   224(%r13), %xmm4        /* s4 */

    movsd   %xmm0, SBUF+0(%rbp)
    movsd   %xmm1, SBUF+8(%rbp)
    movsd   %xmm2, SBUF+16(%rbp)
    movsd   %xmm3, SBUF+24(%rbp)
    movsd   %xmm4, SBUF+32(%rbp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6            /* 2 s1 */
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5            /* s0-2s1+s2 */
    mulsd   %xmm5, %xmm5
    mulsd   .LC1312(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .LC4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .LC3(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* s0-4s1+3s2 */
    mulsd   %xmm6, %xmm6
    mulsd   .LCQ(%rip), %xmm6       /* *0.25 */
    addsd   %xmm6, %xmm5            /* b1 */
    movsd   %xmm5, V_T1(%rbp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC1312(%rip), %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LCQ(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* b2 */
    movsd   %xmm5, V_T2(%rbp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC1312(%rip), %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .LC3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .LC4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LCQ(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* b3 */
    movsd   %xmm5, V_T3(%rbp)

    /* tau = |b1 - b3| */
    movsd   V_T1(%rbp), %xmm6
    subsd   %xmm5, %xmm6
    andpd   .LCABS(%rip), %xmm6     /* tau */

    /* c1 = 1 + tau/(b1+1e-36) */
    movsd   V_T1(%rbp), %xmm7
    addsd   .LCEPS(%rip), %xmm7
    movsd   %xmm6, %xmm8
    divsd   %xmm7, %xmm8
    addsd   .LCONE(%rip), %xmm8     /* c1 */
    /* c2 */
    movsd   V_T2(%rbp), %xmm7
    addsd   .LCEPS(%rip), %xmm7
    movsd   %xmm6, %xmm9
    divsd   %xmm7, %xmm9
    addsd   .LCONE(%rip), %xmm9     /* c2 */
    /* c3 */
    movsd   V_T3(%rbp), %xmm7
    addsd   .LCEPS(%rip), %xmm7
    movsd   %xmm6, %xmm10
    divsd   %xmm7, %xmm10
    addsd   .LCONE(%rip), %xmm10    /* c3 */

    /* ---- right-face value ---- */
    /* p1 = (2s0 - 7s1 + 11s2)/6 */
    movsd   %xmm0, %xmm11
    addsd   %xmm11, %xmm11          /* 2 s0 */
    movsd   %xmm1, %xmm12
    mulsd   .LC7(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movsd   %xmm2, %xmm12
    mulsd   .LC11(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   .LCS(%rip), %xmm11      /* /6 */
    /* p2 = (-s1 + 5s2 + 2s3)/6 */
    xorpd   %xmm12, %xmm12
    subsd   %xmm1, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .LC5(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   .LCS(%rip), %xmm12
    /* p3 = (2s2 + 5s3 - s4)/6 */
    movsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .LC5(%rip), %xmm14
    addsd   %xmm14, %xmm13
    subsd   %xmm4, %xmm13
    mulsd   .LCS(%rip), %xmm13

    /* weights w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
    movsd   %xmm8, %xmm14
    mulsd   .LC01(%rip), %xmm14
    movsd   %xmm9, %xmm15
    mulsd   .LC06(%rip), %xmm15
    movsd   %xmm10, %xmm5
    mulsd   .LC03(%rip), %xmm5
    /* sum */
    movsd   %xmm14, %xmm6
    addsd   %xmm15, %xmm6
    addsd   %xmm5, %xmm6
    /* numerator */
    mulsd   %xmm14, %xmm11
    mulsd   %xmm15, %xmm12
    mulsd   %xmm5, %xmm13
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11
    divsd   %xmm6, %xmm11           /* right value */
    movsd   %xmm11, V_T4(%rbp)

    /* ---- left-face value ---- */
    /* m1 = (-s0 + 5s1 + 2s2)/6 */
    xorpd   %xmm11, %xmm11
    subsd   %xmm0, %xmm11
    movsd   %xmm1, %xmm12
    mulsd   .LC5(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm2, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    mulsd   .LCS(%rip), %xmm11
    /* m2 = (2s1 + 5s2 - s3)/6 */
    movsd   %xmm1, %xmm12
    addsd   %xmm12, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .LC5(%rip), %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm3, %xmm12
    mulsd   .LCS(%rip), %xmm12
    /* m3 = (11s2 - 7s3 + 2s4)/6 */
    movsd   %xmm2, %xmm13
    mulsd   .LC11(%rip), %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .LC7(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .LCS(%rip), %xmm13

    /* weights 0.3*c1, 0.6*c2, 0.1*c3 */
    movsd   %xmm8, %xmm14
    mulsd   .LC03(%rip), %xmm14
    movsd   %xmm9, %xmm15
    mulsd   .LC06(%rip), %xmm15
    movsd   %xmm10, %xmm5
    mulsd   .LC01(%rip), %xmm5
    movsd   %xmm14, %xmm6
    addsd   %xmm15, %xmm6
    addsd   %xmm5, %xmm6
    mulsd   %xmm14, %xmm11
    mulsd   %xmm15, %xmm12
    mulsd   %xmm5, %xmm13
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11
    divsd   %xmm6, %xmm11           /* left value */
    movsd   %xmm11, V_T5(%rbp)

    /* ---- flattening mix: value = f*value + (1-f)*s2 ---- */
    movsd   V_T0(%rbp), %xmm7       /* f */
    movsd   .LCONE(%rip), %xmm8
    subsd   %xmm7, %xmm8            /* 1-f */
    movsd   SBUF+16(%rbp), %xmm2    /* s2 */

    movsd   V_T4(%rbp), %xmm9
    mulsd   %xmm7, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9           /* right */

    movsd   V_T5(%rbp), %xmm11
    mulsd   %xmm7, %xmm11
    movsd   %xmm2, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm11          /* left */

    /* monotonicity: if (right-s2)*(s2-left) <= 0 -> both = s2 */
    movsd   %xmm9, %xmm12
    subsd   %xmm2, %xmm12
    movsd   %xmm2, %xmm13
    subsd   %xmm11, %xmm13
    mulsd   %xmm13, %xmm12
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm12
    ja      .Lmono_ok
    movsd   %xmm2, %xmm9
    movsd   %xmm2, %xmm11
.Lmono_ok:
    /* store into CURR[v], CURL[v] */
    leaq    CURR(%rbp), %rax
    movsd   %xmm9, (%rax,%r12,8)
    leaq    CURL(%rbp), %rax
    movsd   %xmm11, (%rax,%r12,8)

    incq    %r12
    cmpq    $7, %r12
    jb      .Lvar_loop

    /* ---- floors: density(idx0) >= smalldens, pressure(idx4) >= smallpres ---- */
    movsd   V_SDENS(%rbp), %xmm0
    movsd   CURR+0(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, CURR+0(%rbp)
    movsd   CURL+0(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, CURL+0(%rbp)
    movsd   V_SPRES(%rbp), %xmm0
    movsd   CURR+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, CURR+32(%rbp)
    movsd   CURL+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, CURL+32(%rbp)

    /* ---------- if c == -1: just save prevR and continue ---------- */
    cmpq    $-1, V_C(%rbp)
    je      .Lsave_prev

    /* ---------- Step 3/4: face f = c ---------- */
    call    .Lface

.Lsave_prev:
    /* prevR <- curR (7 doubles) */
    movq    $0, %rax
.Lcp_loop:
    movsd   CURR(%rbp,%rax,8), %xmm0
    movsd   %xmm0, PREVR(%rbp,%rax,8)
    incq    %rax
    cmpq    $7, %rax
    jb      .Lcp_loop

    incq    V_C(%rbp)
    movq    V_C(%rbp), %rax
    cmpq    V_N(%rbp), %rax
    jle     .Lcell_loop

    addq    $1024, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================================================================== */
/* .Lflatten : compute flattening coefficient of cell %rbx -> xmm15   */
/* clobbers: rax, rsi, r8..r11, xmm0-xmm15                            */
/* ================================================================== */
.Lflatten:
    movsd   .LCONE(%rip), %xmm15    /* running min, start = 1 */
    movq    $-1, %r11               /* offset k: j = c + k, k = -1,0,1 */
.Lflat_j:
    movq    %rbx, %r8
    addq    %r11, %r8               /* j */
    /* base pointer for cell j:  q + 7*(j+4) */
    movq    V_Q(%rbp), %rsi
    movq    %r8, %rax
    addq    $4, %rax
    imulq   $7, %rax, %rax
    leaq    (%rsi,%rax,8), %r9      /* &q[7*(j+4)] : cell j */

    /* p(j+1) - p(j-1) ; pressure is index 4 */
    movsd   56+32(%r9), %xmm0       /* p_{j+1} */
    movsd   -56+32(%r9), %xmm1      /* p_{j-1} */
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    andpd   .LCABS(%rip), %xmm2     /* d */

    /* denom = |p(j+2) - p(j-2)| , at least 1e-99 */
    movsd   112+32(%r9), %xmm3
    movsd   -112+32(%r9), %xmm4
    subsd   %xmm4, %xmm3
    andpd   .LCABS(%rip), %xmm3
    movsd   .LC1E99(%rip), %xmm4
    maxsd   %xmm4, %xmm3
    /* beta = d / denom */
    movsd   %xmm2, %xmm5
    divsd   %xmm3, %xmm5            /* beta */

    /* z = d / (gamma_j * p_j) ; gamma idx 5, p idx 4 */
    movsd   40(%r9), %xmm6          /* gamma */
    mulsd   32(%r9), %xmm6          /* gamma*p */
    movsd   %xmm2, %xmm7
    divsd   %xmm6, %xmm7            /* z */

    /* if u_{j+1} < u_{j-1} : compute value, else 1 */
    movsd   56+8(%r9), %xmm8        /* u_{j+1} */
    movsd   -56+8(%r9), %xmm9       /* u_{j-1} */
    movsd   .LCONE(%rip), %xmm10    /* default value 1 */
    ucomisd %xmm9, %xmm8
    jae     .Lflat_have             /* not (u+ < u-) -> 1 */

    /* a = clamp((0.85-beta)/0.10, 0, 1) */
    movsd   .LC085(%rip), %xmm11
    subsd   %xmm5, %xmm11
    divsd   .LC010(%rip), %xmm11
    xorpd   %xmm12, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   .LCONE(%rip), %xmm12
    minsd   %xmm12, %xmm11          /* a */
    /* b = min((0.75-z)/0.50, 1) */
    movsd   .LC075(%rip), %xmm13
    subsd   %xmm7, %xmm13
    divsd   .LC050(%rip), %xmm13
    movsd   .LCONE(%rip), %xmm14
    minsd   %xmm14, %xmm13          /* b */
    /* value = max(a,b) */
    movsd   %xmm11, %xmm10
    maxsd   %xmm13, %xmm10

.Lflat_have:
    minsd   %xmm10, %xmm15          /* running min */
    incq    %r11
    cmpq    $1, %r11
    jle     .Lflat_j
    ret

/* ================================================================== */
/* .Lface : compute flux for face f = c (= %rbx), using                */
/*          left  state  = PREVR[0..6]                                 */
/*          right state  = CURL[0..6]                                  */
/* ================================================================== */
.Lface:
    /* copy states to LS/RS */
    xorq    %rax, %rax
.Lfc_cp:
    movsd   PREVR(%rbp,%rax,8), %xmm0
    movsd   %xmm0, LS(%rbp,%rax,8)
    movsd   CURL(%rbp,%rax,8), %xmm0
    movsd   %xmm0, RS(%rbp,%rax,8)
    incq    %rax
    cmpq    $7, %rax
    jb      .Lfc_cp

    /* flux destination pointer: flux + 5*f  */
    movq    V_FLUX(%rbp), %r14
    movq    %rbx, %rax
    imulq   $5, %rax, %rax
    leaq    (%r14,%rax,8), %r14     /* &flux[5*f] */

    /* ---- tiny test: any of rhoL,rhoR,pL,pR in (0, tiny) -> zero flux ---- */
    movsd   V_TINY(%rbp), %xmm15
    xorpd   %xmm14, %xmm14

    movsd   LS+0(%rbp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     .Ltchk1
    ucomisd %xmm15, %xmm0
    jb      .Lzero_flux
.Ltchk1:
    movsd   RS+0(%rbp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     .Ltchk2
    ucomisd %xmm15, %xmm0
    jb      .Lzero_flux
.Ltchk2:
    movsd   LS+32(%rbp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     .Ltchk3
    ucomisd %xmm15, %xmm0
    jb      .Lzero_flux
.Ltchk3:
    movsd   RS+32(%rbp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     .Ltchk4
    ucomisd %xmm15, %xmm0
    jb      .Lzero_flux
.Ltchk4:
    jmp     .Lriemann

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)
    jmp     .Lviscosity

/* ---------------------- Riemann solver ---------------------- */
.Lriemann:
    /* ---- left side quantities ---- */
    leaq    LS(%rbp), %rsi
    leaq    CONSL(%rbp), %rdi
    leaq    FLXL(%rbp), %r8
    call    .Lside                  /* also returns cL in xmm15 */
    movsd   %xmm15, V_T0(%rbp)      /* cL */

    leaq    RS(%rbp), %rsi
    leaq    CONSR(%rbp), %rdi
    leaq    FLXR(%rbp), %r8
    call    .Lside
    movsd   %xmm15, V_T1(%rbp)      /* cR */

    /* SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR) */
    movsd   LS+8(%rbp), %xmm0       /* uL */
    movsd   RS+8(%rbp), %xmm1       /* uR */
    movsd   V_T0(%rbp), %xmm2       /* cL */
    movsd   V_T1(%rbp), %xmm3       /* cR */

    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    minsd   %xmm5, %xmm4            /* SL */
    movsd   %xmm4, V_T2(%rbp)

    movsd   %xmm0, %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm1, %xmm7
    addsd   %xmm3, %xmm7
    maxsd   %xmm7, %xmm6            /* SR */
    movsd   %xmm6, V_T3(%rbp)

    /* ---- hybrid HLL branch? ---- */
    cmpq    $0, V_HYB(%rbp)
    je      .Lhllc
    /* shock[f-1+1] = shock[f] , shock[f+1] */
    movq    V_SHOCK(%rbp), %rax
    movq    (%rax,%rbx,8), %r9      /* shock index f  -> cell f-1 */
    movq    8(%rax,%rbx,8), %r10    /* shock index f+1 -> cell f  */
    orq     %r10, %r9
    jz      .Lhllc

/* ---------- HLL ---------- */
    xorpd   %xmm14, %xmm14
    movsd   V_T2(%rbp), %xmm0       /* SL */
    ucomisd %xmm14, %xmm0
    ja      .Lhll_left
    movsd   V_T3(%rbp), %xmm0       /* SR */
    ucomisd %xmm14, %xmm0
    jb      .Lhll_right

    /* middle: (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL) */
    movsd   V_T2(%rbp), %xmm8       /* SL */
    movsd   V_T3(%rbp), %xmm9       /* SR */
    movsd   %xmm9, %xmm10
    subsd   %xmm8, %xmm10           /* SR-SL */
    movsd   %xmm9, %xmm11
    mulsd   %xmm8, %xmm11           /* SR*SL */
    xorq    %rax, %rax
.Lhll_mid_loop:
    movsd   FLXL(%rbp,%rax,8), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   FLXR(%rbp,%rax,8), %xmm1
    mulsd   %xmm8, %xmm1
    subsd   %xmm1, %xmm0
    movsd   CONSR(%rbp,%rax,8), %xmm2
    subsd   CONSL(%rbp,%rax,8), %xmm2
    mulsd   %xmm11, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lhll_mid_loop
    jmp     .Lviscosity

.Lhll_left:
    xorq    %rax, %rax
.Lhll_l_loop:
    movsd   FLXL(%rbp,%rax,8), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lhll_l_loop
    jmp     .Lviscosity

.Lhll_right:
    xorq    %rax, %rax
.Lhll_r_loop:
    movsd   FLXR(%rbp,%rax,8), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lhll_r_loop
    jmp     .Lviscosity

/* ---------- HLLC ---------- */
.Lhllc:
    xorpd   %xmm14, %xmm14
    movsd   V_T2(%rbp), %xmm0       /* SL */
    ucomisd %xmm14, %xmm0
    jae     .Lhll_left              /* SL >= 0 -> left physical flux */

    /* qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR)
     *      / (rhoR (SR-uR) - rhoL (SL-uL))   */
    movsd   RS+0(%rbp), %xmm1       /* rhoR */
    movsd   RS+8(%rbp), %xmm2       /* uR */
    movsd   LS+0(%rbp), %xmm3       /* rhoL */
    movsd   LS+8(%rbp), %xmm4       /* uL */
    movsd   V_T3(%rbp), %xmm5       /* SR */
    movsd   V_T2(%rbp), %xmm6       /* SL */

    movsd   %xmm5, %xmm7
    subsd   %xmm2, %xmm7            /* SR-uR */
    movsd   %xmm6, %xmm8
    subsd   %xmm4, %xmm8            /* SL-uL */

    movsd   %xmm1, %xmm9
    mulsd   %xmm7, %xmm9            /* rhoR(SR-uR) */
    movsd   %xmm3, %xmm10
    mulsd   %xmm8, %xmm10           /* rhoL(SL-uL) */

    movsd   %xmm9, %xmm11
    mulsd   %xmm2, %xmm11           /* rhoR uR (SR-uR) */
    movsd   %xmm10, %xmm12
    mulsd   %xmm4, %xmm12           /* rhoL uL (SL-uL) */
    subsd   %xmm12, %xmm11
    addsd   LS+32(%rbp), %xmm11     /* + pL */
    subsd   RS+32(%rbp), %xmm11     /* - pR */

    movsd   %xmm9, %xmm13
    subsd   %xmm10, %xmm13          /* denom */
    divsd   %xmm13, %xmm11          /* qs */
    movsd   %xmm11, V_T4(%rbp)

    /* ps = rhoL (SL-uL)(qs-uL) + pL  =  xmm10*(qs-uL) + pL */
    movsd   %xmm11, %xmm0
    subsd   %xmm4, %xmm0
    mulsd   %xmm10, %xmm0
    addsd   LS+32(%rbp), %xmm0
    movsd   %xmm0, V_T5(%rbp)       /* ps */

    /* choose side */
    xorpd   %xmm14, %xmm14
    movsd   V_T4(%rbp), %xmm11
    ucomisd %xmm14, %xmm11
    jae     .Lhllc_left_star
    movsd   V_T3(%rbp), %xmm0       /* SR */
    ucomisd %xmm14, %xmm0
    jb      .Lhll_right
    /* right star */
    leaq    RS(%rbp), %rsi
    leaq    CONSR(%rbp), %rdi
    leaq    FLXR(%rbp), %r8
    movsd   V_T3(%rbp), %xmm15      /* S = SR */
    jmp     .Lhllc_star

.Lhllc_left_star:
    leaq    LS(%rbp), %rsi
    leaq    CONSL(%rbp), %rdi
    leaq    FLXL(%rbp), %r8
    movsd   V_T2(%rbp), %xmm15      /* S = SL */

.Lhllc_star:
    /* rsi=state, rdi=cons, r8=flux, xmm15=S */
    movsd   %xmm15, V_T6(%rbp)      /* S */
    movsd   V_T4(%rbp), %xmm0       /* qs */
    movsd   %xmm15, %xmm1
    subsd   %xmm0, %xmm1            /* S - qs */
    movsd   %xmm1, V_T7(%rbp)
    movsd   8(%rsi), %xmm2          /* u */
    movsd   %xmm15, %xmm3
    subsd   %xmm2, %xmm3            /* S - u */
    divsd   %xmm1, %xmm3            /* r */

    movsd   0(%rsi), %xmm4          /* rho */
    movsd   %xmm4, %xmm5
    mulsd   %xmm3, %xmm5            /* rho r : star[0] */
    movsd   %xmm5, STAR+0(%rbp)
    movsd   %xmm5, %xmm6
    mulsd   %xmm0, %xmm6            /* rho r qs : star[1] */
    movsd   %xmm6, STAR+8(%rbp)
    movsd   16(%rsi), %xmm7         /* v */
    mulsd   %xmm4, %xmm7
    mulsd   %xmm3, %xmm7            /* rho v r */
    movsd   %xmm7, STAR+16(%rbp)
    movsd   24(%rsi), %xmm8         /* w */
    mulsd   %xmm4, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, STAR+24(%rbp)
    /* E r + (ps qs - p u)/(S - qs) */
    movsd   32(%rdi), %xmm9         /* E = cons[4] */
    mulsd   %xmm3, %xmm9
    movsd   V_T5(%rbp), %xmm10      /* ps */
    mulsd   %xmm0, %xmm10           /* ps*qs */
    movsd   32(%rsi), %xmm11        /* p */
    mulsd   %xmm2, %xmm11           /* p*u */
    subsd   %xmm11, %xmm10
    divsd   V_T7(%rbp), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, STAR+32(%rbp)

    /* flux = Fside + S*(star - cons) */
    movsd   V_T6(%rbp), %xmm15
    xorq    %rax, %rax
.Lstar_loop:
    movsd   STAR(%rbp,%rax,8), %xmm0
    subsd   (%rdi,%rax,8), %xmm0
    mulsd   %xmm15, %xmm0
    addsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lstar_loop

/* ---------------------- Step 4: viscosity ---------------------- */
.Lviscosity:
    /* cells A = f-1, B = f, raw q values */
    movq    V_Q(%rbp), %rsi
    movq    %rbx, %rax
    addq    $3, %rax                /* (f-1)+4 */
    imulq   $7, %rax, %rax
    leaq    (%rsi,%rax,8), %r9      /* cell A */
    leaq    56(%r9), %r10           /* cell B */

    /* nu = cvisc * max(uA - uB, 0) */
    movsd   8(%r9), %xmm0
    subsd   8(%r10), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   V_CVISC(%rbp), %xmm0    /* nu */
    movsd   %xmm0, V_T0(%rbp)

    /* conserved of A -> CONSL, of B -> CONSR  (recompute with q cell values) */
    movq    %r9, %rsi
    leaq    CONSL(%rbp), %rdi
    call    .Lcons_only
    movq    %r10, %rsi
    leaq    CONSR(%rbp), %rdi
    call    .Lcons_only

    movsd   V_T0(%rbp), %xmm15
    xorq    %rax, %rax
.Lvisc_loop:
    movsd   CONSL(%rbp,%rax,8), %xmm0
    subsd   CONSR(%rbp,%rax,8), %xmm0
    mulsd   %xmm15, %xmm0
    addsd   (%r14,%rax,8), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lvisc_loop
    ret

/* ================================================================== */
/* .Lside : from state at %rsi (7 doubles) compute                     */
/*          conserved -> %rdi (5), physical flux -> %r8 (5),           */
/*          sound speed -> xmm15                                       */
/* ================================================================== */
.Lside:
    movsd   0(%rsi), %xmm0          /* rho */
    movsd   8(%rsi), %xmm1          /* u */
    movsd   16(%rsi), %xmm2         /* v */
    movsd   24(%rsi), %xmm3         /* w */
    movsd   32(%rsi), %xmm4         /* p */
    movsd   40(%rsi), %xmm5         /* gamma */
    movsd   48(%rsi), %xmm6         /* eint per volume */

    /* sound speed = sqrt(gamma*p/rho) */
    movsd   %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm15

    /* ke = 0.5*rho*(u^2+v^2+w^2) */
    movsd   %xmm1, %xmm8
    mulsd   %xmm8, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8            /* u^2+v^2+w^2 */
    mulsd   %xmm0, %xmm8
    mulsd   .LCH(%rip), %xmm8       /* *0.5 */
    addsd   %xmm6, %xmm8            /* E */

    /* conserved */
    movsd   %xmm0, 0(%rdi)
    movsd   %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 8(%rdi)          /* rho u */
    movsd   %xmm0, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm10, 16(%rdi)        /* rho v */
    movsd   %xmm0, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   %xmm11, 24(%rdi)        /* rho w */
    movsd   %xmm8, 32(%rdi)         /* E */

    /* physical flux */
    movsd   %xmm9, 0(%r8)           /* rho u */
    movsd   %xmm9, %xmm12
    mulsd   %xmm1, %xmm12
    addsd   %xmm4, %xmm12
    movsd   %xmm12, 8(%r8)          /* rho u^2 + p */
    movsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm12, 16(%r8)         /* rho u v */
    movsd   %xmm9, %xmm12
    mulsd   %xmm3, %xmm12
    movsd   %xmm12, 24(%r8)         /* rho u w */
    movsd   %xmm8, %xmm12
    addsd   %xmm4, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm12, 32(%r8)         /* (E+p) u */
    ret

/* ================================================================== */
/* .Lcons_only : conserved vector from state at %rsi -> %rdi           */
/* ================================================================== */
.Lcons_only:
    movsd   0(%rsi), %xmm0          /* rho */
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movsd   48(%rsi), %xmm6         /* eint */

    movsd   %xmm1, %xmm8
    mulsd   %xmm8, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   .LCH(%rip), %xmm8
    addsd   %xmm6, %xmm8

    movsd   %xmm0, 0(%rdi)
    movsd   %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 8(%rdi)
    movsd   %xmm0, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm10, 16(%rdi)
    movsd   %xmm0, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   %xmm11, 24(%rdi)
    movsd   %xmm8, 32(%rdi)
    ret

    .size spark_faceflux, .-spark_faceflux

/* ---------------------------- constants ---------------------------- */
    .section .rodata
    .align 16
.LCABS:  .quad 0x7fffffffffffffff
         .quad 0x7fffffffffffffff
    .align 8
.LCONE:  .double 1.0
.LCH:    .double 0.5
.LCQ:    .double 0.25
.LCS:    .double 0.16666666666666666666666666666666666
.LC3:    .double 3.0
.LC4:    .double 4.0
.LC5:    .double 5.0
.LC7:    .double 7.0
.LC11:   .double 11.0
.LC1312: .double 1.0833333333333333333333333333333333
.LCEPS:  .double 1.0e-36
.LC01:   .double 0.1
.LC03:   .double 0.3
.LC06:   .double 0.6
.LC085:  .double 0.85
.LC075:  .double 0.75
.LC010:  .double 0.1
.LC050:  .double 0.5
.LC1E99: .double 1.0e-99
    .section .note.GNU-stack,"",@progbits
