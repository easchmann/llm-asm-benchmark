/* spark_faceflux: x86-64 SysV, AVX (no AVX-512)
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *   16(%rbp) = flux
 *
 * Loop over cells c = -1 .. n.  At cell c we build left[c] and right[c].
 * Keeping right[c-1] in PREVR, cell c (for c >= 0) yields face f = c with
 * L = right[c-1], R = left[c].
 */

    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

/* ---------------- stack frame, all relative to %rbp ----------------
 * Everything is inside a 1024-byte region below %rbp (minus the 5 pushes).
 * Slot assignment (byte offsets from %rbp), 8-byte granularity:
 *
 *   -8    flux pointer
 *   -16   n
 *   -24   q
 *   -32   shock
 *   -40   hybrid
 *   -48   tiny
 *   -56   smalldens
 *   -64   smallpres
 *   -72   cvisc
 *   -80   c (current cell index)
 *   -88   flat[c]
 *   -96   qstar
 *   -104  pstar
 *   -112  SL
 *   -120  SR
 *   -128  EL
 *   -136  ER
 *   -144  tmpA
 *   -152  tmpB
 *   -160  Sstar (selected wave speed)
 *   -168  Ek    (selected energy)
 *   -176  nu
 *   -184  spare
 *   -192  spare
 *
 *   PREVR  : -256 .. -200   (7 doubles, 56 bytes)   base -256
 *   CURR   : -320 .. -264   base -320
 *   CURL   : -384 .. -328   base -384
 *   FL     : -424 .. -392   (5 doubles, 40 bytes)   base -424
 *   UL     : -464 .. -432   base -464
 *   FR     : -504 .. -472   base -504
 *   UR     : -544 .. -512   base -544
 *   FOUT   : -584 .. -552   base -584
 *   CA     : -624 .. -592   base -624
 *   CB     : -664 .. -632   base -664
 *
 * Frame reserved: 1024 bytes, so the deepest used offset (-664) is safe.
 * ------------------------------------------------------------------- */

#define F_FLUX     -8
#define F_N       -16
#define F_Q       -24
#define F_SHOCK   -32
#define F_HYB     -40
#define F_TINY    -48
#define F_SDENS   -56
#define F_SPRES   -64
#define F_CVISC   -72
#define F_C       -80
#define F_FLAT    -88
#define F_QS      -96
#define F_PS     -104
#define F_SL     -112
#define F_SR     -120
#define F_EL     -128
#define F_ER     -136
#define F_TA     -144
#define F_TB     -152
#define F_SS     -160
#define F_EK     -168
#define F_NU     -176

#define PREVR    -256
#define CURR     -320
#define CURL     -384
#define FLV      -424
#define ULV      -464
#define FRV      -504
#define URV      -544
#define FOUT     -584
#define CAV      -624
#define CBV      -664

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp
    andq    $-32, %rsp              /* keep plenty of room, stay aligned */

    /* NOTE: after andq, %rsp may move down but never up, so all the
       negative offsets from %rbp listed above remain below %rbp and
       above %rsp.  Verify: %rbp - 664 is the lowest slot used; %rsp is
       at most %rbp - 40 - 1024 = %rbp - 1064 (then rounded down). OK. */

    movq    %rdi, F_N(%rbp)
    movq    %rsi, F_Q(%rbp)
    movq    %rdx, F_SHOCK(%rbp)
    movq    %rcx, F_HYB(%rbp)
    vmovsd  %xmm0, F_TINY(%rbp)
    vmovsd  %xmm1, F_SDENS(%rbp)
    vmovsd  %xmm2, F_SPRES(%rbp)
    vmovsd  %xmm3, F_CVISC(%rbp)
    movq    16(%rbp), %rax
    movq    %rax, F_FLUX(%rbp)

    movq    $-1, %rbx               /* c = -1 */
    movq    %rbx, F_C(%rbp)

/* ====================================================================== */
.Lcell_loop:
    movq    F_C(%rbp), %rbx                 /* rbx = c, preserved below */

/* ---------------- STEP 1: flattening coefficient ---------------------- */
    vmovsd  .LCone(%rip), %xmm9              /* m = 1 */
    leaq    -1(%rbx), %r12                   /* j = c-1 */
    movl    $3, %r13d

.Lflat_j:
    movq    F_Q(%rbp), %rsi
    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rax, %rsi                       /* rsi -> cell j */

    /* d1 = |p[j+1] - p[j-1]| ; p at +32 within a cell, cell stride 56 */
    vmovsd  88(%rsi), %xmm0                  /* p[j+1] */
    vsubsd  -24(%rsi), %xmm0, %xmm0          /* - p[j-1] */
    vandpd  .LCabs(%rip), %xmm0, %xmm0       /* d1 */

    /* d2 = |p[j+2] - p[j-2]| */
    vmovsd  144(%rsi), %xmm1
    vsubsd  -80(%rsi), %xmm1, %xmm1
    vandpd  .LCabs(%rip), %xmm1, %xmm1
    vmaxsd  .LC1e99(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2              /* beta */

    /* z = d1 / (gamma[j]*p[j]) */
    vmovsd  40(%rsi), %xmm3
    vmulsd  32(%rsi), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3              /* z */

    /* g = max(0, min(1, (0.85-beta)/0.10)) */
    vmovsd  .LCp85(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vmulsd  .LCr10(%rip), %xmm4, %xmm4
    vminsd  .LCone(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4              /* g */

    /* if u[j+1] < u[j-1] : g = max(g, min(1,(0.75-z)/0.5)) else g = 1 */
    vmovsd  64(%rsi), %xmm6                  /* u[j+1] */
    vmovsd  -48(%rsi), %xmm7                 /* u[j-1] */
    vcomisd %xmm7, %xmm6
    jb      .Lflat_lt
    vmovsd  .LCone(%rip), %xmm4
    jmp     .Lflat_g
.Lflat_lt:
    vmovsd  .LCp75(%rip), %xmm8
    vsubsd  %xmm3, %xmm8, %xmm8
    vmulsd  .LCr2(%rip), %xmm8, %xmm8
    vminsd  .LCone(%rip), %xmm8, %xmm8
    vmaxsd  %xmm8, %xmm4, %xmm4
.Lflat_g:
    vminsd  %xmm4, %xmm9, %xmm9

    incq    %r12
    decl    %r13d
    jnz     .Lflat_j

    vmovsd  %xmm9, F_FLAT(%rbp)

/* ---------------- STEP 2: WENO reconstruction, k = 0..6 --------------- */
    xorl    %r13d, %r13d                     /* k */
.Lvar_loop:
    /* s0 = q[cell c-2][k] : q + 56*(c-2+4) + 8*k = q + 56*(c+2) + 8*k */
    movq    F_Q(%rbp), %rsi
    leaq    2(%rbx), %rax
    imulq   $56, %rax, %rax
    addq    %rax, %rsi
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rsi

    vmovsd    0(%rsi), %xmm0                 /* s0 */
    vmovsd   56(%rsi), %xmm1                 /* s1 */
    vmovsd  112(%rsi), %xmm2                 /* s2 */
    vmovsd  168(%rsi), %xmm3                 /* s3 */
    vmovsd  224(%rsi), %xmm4                 /* s4 */

    /* ---- b1 ---- */
    vaddsd  %xmm1, %xmm1, %xmm5              /* 2 s1 */
    vmovapd %xmm0, %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6              /* s0-2s1+s2 */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC1312(%rip), %xmm6, %xmm6
    vmulsd  .LCfour(%rip), %xmm1, %xmm7      /* 4 s1 */
    vmovapd %xmm0, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm8
    vmulsd  .LCthree(%rip), %xmm2, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8              /* s0-4s1+3s2 */
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LCqtr(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm6, %xmm6              /* xmm6 = b1 */

    /* ---- b2 ---- */
    vaddsd  %xmm2, %xmm2, %xmm5              /* 2 s2 */
    vmovapd %xmm1, %xmm7
    vsubsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7              /* s1-2s2+s3 */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC1312(%rip), %xmm7, %xmm7
    vsubsd  %xmm3, %xmm1, %xmm8              /* s1-s3 */
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LCqtr(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7              /* xmm7 = b2 */

    /* ---- b3 ---- */
    vaddsd  %xmm3, %xmm3, %xmm5              /* 2 s3 */
    vmovapd %xmm2, %xmm8
    vsubsd  %xmm5, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8              /* s2-2s3+s4 */
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC1312(%rip), %xmm8, %xmm8
    vmulsd  .LCthree(%rip), %xmm2, %xmm5
    vmulsd  .LCfour(%rip), %xmm3, %xmm10
    vsubsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5              /* 3s2-4s3+s4 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LCqtr(%rip), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8              /* xmm8 = b3 */

    /* tau = |b1 - b3| */
    vsubsd  %xmm8, %xmm6, %xmm5
    vandpd  .LCabs(%rip), %xmm5, %xmm5       /* tau */

    /* ck = 1 + tau/(bk + 1e-36)  -> xmm9=c1, xmm10=c2, xmm11=c3 */
    vmovsd  .LC1e36(%rip), %xmm12
    vaddsd  %xmm12, %xmm6, %xmm9
    vdivsd  %xmm9, %xmm5, %xmm9
    vaddsd  .LCone(%rip), %xmm9, %xmm9
    vaddsd  %xmm12, %xmm7, %xmm10
    vdivsd  %xmm10, %xmm5, %xmm10
    vaddsd  .LCone(%rip), %xmm10, %xmm10
    vaddsd  %xmm12, %xmm8, %xmm11
    vdivsd  %xmm11, %xmm5, %xmm11
    vaddsd  .LCone(%rip), %xmm11, %xmm11

    /* ================= right reconstruction ================= */
    vmulsd  .LCd1(%rip), %xmm9,  %xmm5       /* a1 = 0.1*c1 */
    vmulsd  .LCd2(%rip), %xmm10, %xmm6       /* a2 = 0.6*c2 */
    vmulsd  .LCd3(%rip), %xmm11, %xmm7       /* a3 = 0.3*c3 */
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5              /* w1 */
    vdivsd  %xmm8, %xmm6, %xmm6              /* w2 */
    vdivsd  %xmm8, %xmm7, %xmm7              /* w3 */

    /* (2 s0 - 7 s1 + 11 s2)/6 */
    vaddsd  %xmm0, %xmm0, %xmm8
    vmulsd  .LCseven(%rip), %xmm1, %xmm12
    vsubsd  %xmm12, %xmm8, %xmm8
    vmulsd  .LCeleven(%rip), %xmm2, %xmm12
    vaddsd  %xmm12, %xmm8, %xmm8
    vmulsd  .LCsixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm5, %xmm8, %xmm13             /* acc */

    /* (-s1 + 5 s2 + 2 s3)/6 */
    vmulsd  .LCfive(%rip), %xmm2, %xmm8
    vsubsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm3, %xmm8, %xmm8
    vmulsd  .LCsixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm13, %xmm13

    /* (2 s2 + 5 s3 - s4)/6 */
    vaddsd  %xmm2, %xmm2, %xmm8
    vmulsd  .LCfive(%rip), %xmm3, %xmm12
    vaddsd  %xmm12, %xmm8, %xmm8
    vsubsd  %xmm4, %xmm8, %xmm8
    vmulsd  .LCsixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm13, %xmm13            /* xmm13 = r */

    /* ================= left reconstruction ================= */
    vmulsd  .LCd3(%rip), %xmm9,  %xmm5       /* a1 = 0.3*c1 */
    vmulsd  .LCd2(%rip), %xmm10, %xmm6       /* a2 = 0.6*c2 */
    vmulsd  .LCd1(%rip), %xmm11, %xmm7       /* a3 = 0.1*c3 */
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5
    vdivsd  %xmm8, %xmm6, %xmm6
    vdivsd  %xmm8, %xmm7, %xmm7

    /* (-s0 + 5 s1 + 2 s2)/6 */
    vmulsd  .LCfive(%rip), %xmm1, %xmm8
    vsubsd  %xmm0, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vmulsd  .LCsixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm5, %xmm8, %xmm14             /* acc */

    /* (2 s1 + 5 s2 - s3)/6 */
    vaddsd  %xmm1, %xmm1, %xmm8
    vmulsd  .LCfive(%rip), %xmm2, %xmm12
    vaddsd  %xmm12, %xmm8, %xmm8
    vsubsd  %xmm3, %xmm8, %xmm8
    vmulsd  .LCsixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm14, %xmm14

    /* (11 s2 - 7 s3 + 2 s4)/6 */
    vmulsd  .LCeleven(%rip), %xmm2, %xmm8
    vmulsd  .LCseven(%rip), %xmm3, %xmm12
    vsubsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  .LCsixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm14, %xmm14            /* xmm14 = l */

    /* flattening blend */
    vmovsd  F_FLAT(%rbp), %xmm9
    vmovsd  .LCone(%rip), %xmm8
    vsubsd  %xmm9, %xmm8, %xmm8              /* 1-flat */
    vmulsd  %xmm2, %xmm8, %xmm8              /* (1-flat)*s2 */
    vmulsd  %xmm9, %xmm13, %xmm13
    vaddsd  %xmm8, %xmm13, %xmm13
    vmulsd  %xmm9, %xmm14, %xmm14
    vaddsd  %xmm8, %xmm14, %xmm14

    /* monotonicity: if (r-s2)*(s2-l) <= 0 -> r = l = s2 */
    vsubsd  %xmm2, %xmm13, %xmm5
    vsubsd  %xmm14, %xmm2, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm7, %xmm7, %xmm7
    vcomisd %xmm7, %xmm5
    ja      .Lmono_ok
    vmovapd %xmm2, %xmm13
    vmovapd %xmm2, %xmm14
.Lmono_ok:
    leaq    CURR(%rbp), %rax
    vmovsd  %xmm13, (%rax,%r13,8)
    leaq    CURL(%rbp), %rax
    vmovsd  %xmm14, (%rax,%r13,8)

    incq    %r13
    cmpq    $7, %r13
    jl      .Lvar_loop

    /* floors on rho and p */
    vmovsd  F_SDENS(%rbp), %xmm0
    vmovsd  F_SPRES(%rbp), %xmm1
    vmovsd  CURR+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, CURR+0(%rbp)
    vmovsd  CURR+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, CURR+32(%rbp)
    vmovsd  CURL+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, CURL+0(%rbp)
    vmovsd  CURL+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, CURL+32(%rbp)

    /* c == -1 : only save right[-1] */
    cmpq    $-1, %rbx
    je      .Lsave_prev_only

/* ---------------- STEP 3: Riemann solver ----------------------------- */
    /* tiny test on rho_L, p_L, rho_R, p_R */
    vmovsd  F_TINY(%rbp), %xmm15
    vxorpd  %xmm14, %xmm14, %xmm14
    xorl    %r13d, %r13d

    vmovsd  PREVR+0(%rbp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     .Lt1
    vcomisd %xmm15, %xmm0
    jae     .Lt1
    movl    $1, %r13d
.Lt1:
    vmovsd  PREVR+32(%rbp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     .Lt2
    vcomisd %xmm15, %xmm0
    jae     .Lt2
    movl    $1, %r13d
.Lt2:
    vmovsd  CURL+0(%rbp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     .Lt3
    vcomisd %xmm15, %xmm0
    jae     .Lt3
    movl    $1, %r13d
.Lt3:
    vmovsd  CURL+32(%rbp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     .Lt4
    vcomisd %xmm15, %xmm0
    jae     .Lt4
    movl    $1, %r13d
.Lt4:
    testl   %r13d, %r13d
    jz      .Lriemann

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+0(%rbp)
    vmovsd  %xmm0, FOUT+8(%rbp)
    vmovsd  %xmm0, FOUT+16(%rbp)
    vmovsd  %xmm0, FOUT+24(%rbp)
    vmovsd  %xmm0, FOUT+32(%rbp)
    jmp     .Lvisc

.Lriemann:
    /* cL, cR */
    vmovsd  PREVR+40(%rbp), %xmm0
    vmulsd  PREVR+32(%rbp), %xmm0, %xmm0
    vdivsd  PREVR+0(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0              /* cL */
    vmovsd  CURL+40(%rbp), %xmm1
    vmulsd  CURL+32(%rbp), %xmm1, %xmm1
    vdivsd  CURL+0(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1              /* cR */

    vmovsd  PREVR+8(%rbp), %xmm2             /* uL */
    vmovsd  CURL+8(%rbp), %xmm3              /* uR */
    vsubsd  %xmm0, %xmm2, %xmm4
    vsubsd  %xmm1, %xmm3, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, F_SL(%rbp)
    vaddsd  %xmm0, %xmm2, %xmm4
    vaddsd  %xmm1, %xmm3, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, F_SR(%rbp)

    /* ---- U_L, F_L ---- */
    leaq    PREVR(%rbp), %rsi
    leaq    ULV(%rbp), %rdi
    leaq    FLV(%rbp), %r8
    vmovsd   0(%rsi), %xmm0                  /* rho */
    vmovsd   8(%rsi), %xmm1                  /* u */
    vmovsd  16(%rsi), %xmm2                  /* v */
    vmovsd  24(%rsi), %xmm3                  /* w */
    vmovsd  32(%rsi), %xmm4                  /* p */
    vmovsd  48(%rsi), %xmm5                  /* re */
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmulsd  .LChalf(%rip), %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6              /* E */
    vmovsd  %xmm6, F_EL(%rbp)
    vmovsd  %xmm0,  0(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm7              /* rho*u */
    vmovsd  %xmm7,  8(%rdi)
    vmulsd  %xmm2, %xmm0, %xmm8
    vmovsd  %xmm8, 16(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm9
    vmovsd  %xmm9, 24(%rdi)
    vmovsd  %xmm6, 32(%rdi)
    vmovsd  %xmm7,  0(%r8)
    vmulsd  %xmm1, %xmm7, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r8)
    vmulsd  %xmm2, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%r8)
    vmulsd  %xmm3, %xmm7, %xmm10
    vmovsd  %xmm10, 24(%r8)
    vaddsd  %xmm4, %xmm6, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r8)

    /* ---- U_R, F_R ---- */
    leaq    CURL(%rbp), %rsi
    leaq    URV(%rbp), %rdi
    leaq    FRV(%rbp), %r8
    vmovsd   0(%rsi), %xmm0
    vmovsd   8(%rsi), %xmm1
    vmovsd  16(%rsi), %xmm2
    vmovsd  24(%rsi), %xmm3
    vmovsd  32(%rsi), %xmm4
    vmovsd  48(%rsi), %xmm5
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmulsd  .LChalf(%rip), %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6              /* E */
    vmovsd  %xmm6, F_ER(%rbp)
    vmovsd  %xmm0,  0(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm7
    vmovsd  %xmm7,  8(%rdi)
    vmulsd  %xmm2, %xmm0, %xmm8
    vmovsd  %xmm8, 16(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm9
    vmovsd  %xmm9, 24(%rdi)
    vmovsd  %xmm6, 32(%rdi)
    vmovsd  %xmm7,  0(%r8)
    vmulsd  %xmm1, %xmm7, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r8)
    vmulsd  %xmm2, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%r8)
    vmulsd  %xmm3, %xmm7, %xmm10
    vmovsd  %xmm10, 24(%r8)
    vaddsd  %xmm4, %xmm6, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r8)

    /* hybrid && (shock[f-1] || shock[f]) ?
       shock of cell i is shock[i+1]; here cells f-1 and f, f = c = rbx
       -> shock[c] and shock[c+1] */
    movq    F_HYB(%rbp), %rax
    testq   %rax, %rax
    jz      .Lhllc
    movq    F_SHOCK(%rbp), %rsi
    movq    (%rsi,%rbx,8), %rax
    testq   %rax, %rax
    jnz     .Lhll
    movq    8(%rsi,%rbx,8), %rax
    testq   %rax, %rax
    jnz     .Lhll
    jmp     .Lhllc

/* ---------------- HLL ---------------- */
.Lhll:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  F_SL(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    ja      .Lcpy_FL
    vmovsd  F_SR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jb      .Lcpy_FR

    vmovsd  F_SL(%rbp), %xmm8                /* SL */
    vmovsd  F_SR(%rbp), %xmm9                /* SR */
    vsubsd  %xmm8, %xmm9, %xmm10             /* SR-SL */
    vmulsd  %xmm8, %xmm9, %xmm11             /* SR*SL */
    xorl    %r13d, %r13d
.Lhll_loop:
    leaq    FLV(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    leaq    FRV(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    leaq    URV(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm2
    leaq    ULV(%rbp), %rax
    vsubsd  (%rax,%r13,8), %xmm2, %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm10, %xmm0, %xmm0
    leaq    FOUT(%rbp), %rax
    vmovsd  %xmm0, (%rax,%r13,8)
    incq    %r13
    cmpq    $5, %r13
    jl      .Lhll_loop
    jmp     .Lvisc

.Lcpy_FL:
    vmovsd  FLV+0(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+0(%rbp)
    vmovsd  FLV+8(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+8(%rbp)
    vmovsd  FLV+16(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+16(%rbp)
    vmovsd  FLV+24(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+24(%rbp)
    vmovsd  FLV+32(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+32(%rbp)
    jmp     .Lvisc

.Lcpy_FR:
    vmovsd  FRV+0(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+0(%rbp)
    vmovsd  FRV+8(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+8(%rbp)
    vmovsd  FRV+16(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+16(%rbp)
    vmovsd  FRV+24(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+24(%rbp)
    vmovsd  FRV+32(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+32(%rbp)
    jmp     .Lvisc

/* ---------------- HLLC ---------------- */
.Lhllc:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  F_SL(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jae     .Lcpy_FL

    vmovsd  F_SL(%rbp), %xmm8                /* SL */
    vmovsd  F_SR(%rbp), %xmm9                /* SR */
    vmovsd  CURL+0(%rbp), %xmm0              /* rhoR */
    vmovsd  CURL+8(%rbp), %xmm1              /* uR */
    vsubsd  %xmm1, %xmm9, %xmm2              /* SR-uR */
    vmovsd  PREVR+0(%rbp), %xmm3             /* rhoL */
    vmovsd  PREVR+8(%rbp), %xmm4             /* uL */
    vsubsd  %xmm4, %xmm8, %xmm5              /* SL-uL */
    vmulsd  %xmm0, %xmm2, %xmm6              /* rhoR*(SR-uR) */
    vmulsd  %xmm3, %xmm5, %xmm7              /* rhoL*(SL-uL) */
    vmulsd  %xmm1, %xmm6, %xmm10
    vmulsd  %xmm4, %xmm7, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10
    vaddsd  PREVR+32(%rbp), %xmm10, %xmm10
    vsubsd  CURL+32(%rbp), %xmm10, %xmm10
    vsubsd  %xmm7, %xmm6, %xmm12
    vdivsd  %xmm12, %xmm10, %xmm10           /* qs */
    vmovsd  %xmm10, F_QS(%rbp)

    vsubsd  %xmm4, %xmm10, %xmm13            /* qs-uL */
    vmulsd  %xmm7, %xmm13, %xmm13
    vaddsd  PREVR+32(%rbp), %xmm13, %xmm13   /* ps */
    vmovsd  %xmm13, F_PS(%rbp)

    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm10
    jae     .Lstar_L
    vmovsd  F_SR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jae     .Lstar_R
    jmp     .Lcpy_FR

.Lstar_L:
    leaq    PREVR(%rbp), %rsi                /* K state */
    leaq    ULV(%rbp), %rdi                  /* U_K */
    leaq    FLV(%rbp), %r8                   /* F_K */
    vmovsd  F_SL(%rbp), %xmm0
    vmovsd  %xmm0, F_SS(%rbp)
    vmovsd  F_EL(%rbp), %xmm0
    vmovsd  %xmm0, F_EK(%rbp)
    jmp     .Lstar_common

.Lstar_R:
    leaq    CURL(%rbp), %rsi
    leaq    URV(%rbp), %rdi
    leaq    FRV(%rbp), %r8
    vmovsd  F_SR(%rbp), %xmm0
    vmovsd  %xmm0, F_SS(%rbp)
    vmovsd  F_ER(%rbp), %xmm0
    vmovsd  %xmm0, F_EK(%rbp)

.Lstar_common:
    vmovsd  F_SS(%rbp), %xmm15               /* S */
    vmovsd  F_QS(%rbp), %xmm10               /* qs */
    vsubsd  %xmm10, %xmm15, %xmm11           /* d = S - qs */
    vmovsd   0(%rsi), %xmm0                  /* rho_K */
    vmovsd   8(%rsi), %xmm1                  /* u_K */
    vsubsd  %xmm1, %xmm15, %xmm2             /* S - u_K */
    vdivsd  %xmm11, %xmm2, %xmm3             /* (S-u_K)/d */
    vmulsd  %xmm0, %xmm3, %xmm4              /* fac */

    vmovapd %xmm4, %xmm5                     /* Us0 */
    vmulsd  %xmm10, %xmm4, %xmm6             /* Us1 = fac*qs */
    vmovsd  16(%rsi), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7              /* Us2 = fac*v */
    vmovsd  24(%rsi), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8              /* Us3 = fac*w */
    vmovsd  F_EK(%rbp), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9              /* E_K*(S-u)/d */
    vmovsd  F_PS(%rbp), %xmm12
    vmulsd  %xmm10, %xmm12, %xmm12           /* ps*qs */
    vmovsd  32(%rsi), %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13            /* p_K*u_K */
    vsubsd  %xmm13, %xmm12, %xmm12
    vdivsd  %xmm11, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm9, %xmm9             /* Us4 */

    /* F = F_K + S*(Us - U_K) */
    vsubsd   0(%rdi), %xmm5, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd   0(%r8), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+0(%rbp)
    vsubsd   8(%rdi), %xmm6, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd   8(%r8), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+8(%rbp)
    vsubsd  16(%rdi), %xmm7, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  16(%r8), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+16(%rbp)
    vsubsd  24(%rdi), %xmm8, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  24(%r8), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+24(%rbp)
    vsubsd  32(%rdi), %xmm9, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  32(%r8), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+32(%rbp)

/* ---------------- STEP 4: artificial viscosity ----------------------- */
.Lvisc:
    movq    F_Q(%rbp), %rsi
    leaq    3(%rbx), %rax                    /* (c-1)+4 */
    imulq   $56, %rax, %rax
    addq    %rax, %rsi                       /* -> cell A = c-1 */

    vmovsd   8(%rsi), %xmm0                  /* uA */
    vmovsd  64(%rsi), %xmm1                  /* uB */
    vsubsd  %xmm1, %xmm0, %xmm2              /* uA-uB */
    vxorpd  %xmm3, %xmm3, %xmm3
    vmaxsd  %xmm3, %xmm2, %xmm2
    vmulsd  F_CVISC(%rbp), %xmm2, %xmm2      /* nu */
    vmovsd  %xmm2, F_NU(%rbp)

    /* C_A -> CAV */
    leaq    CAV(%rbp), %rdi
    vmovsd   0(%rsi), %xmm4
    vmovsd   8(%rsi), %xmm5
    vmovsd  16(%rsi), %xmm6
    vmovsd  24(%rsi), %xmm7
    vmovsd  48(%rsi), %xmm8
    vmulsd  %xmm5, %xmm5, %xmm9
    vmulsd  %xmm6, %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm7, %xmm7, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  .LChalf(%rip), %xmm9, %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9
    vmovsd  %xmm4,  0(%rdi)
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5,  8(%rdi)
    vmulsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, 16(%rdi)
    vmulsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, 24(%rdi)
    vmovsd  %xmm9, 32(%rdi)

    /* C_B -> CBV (cell B at rsi+56) */
    leaq    CBV(%rbp), %rdi
    vmovsd   56(%rsi), %xmm4
    vmovsd   64(%rsi), %xmm5
    vmovsd   72(%rsi), %xmm6
    vmovsd   80(%rsi), %xmm7
    vmovsd  104(%rsi), %xmm8
    vmulsd  %xmm5, %xmm5, %xmm9
    vmulsd  %xmm6, %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm7, %xmm7, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  .LChalf(%rip), %xmm9, %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9
    vmovsd  %xmm4,  0(%rdi)
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5,  8(%rdi)
    vmulsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, 16(%rdi)
    vmulsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, 24(%rdi)
    vmovsd  %xmm9, 32(%rdi)

    /* flux[5*f + v] = FOUT[v] + nu*(CA[v] - CB[v]) */
    movq    F_FLUX(%rbp), %rdi
    leaq    (%rbx,%rbx,4), %rax              /* 5*f */
    leaq    (%rdi,%rax,8), %rdi
    vmovsd  F_NU(%rbp), %xmm2

    leaq    CAV(%rbp), %rsi
    leaq    CBV(%rbp), %r8
    leaq    FOUT(%rbp), %r9
    xorl    %r13d, %r13d
.Lvisc_loop:
    vmovsd  (%rsi,%r13,8), %xmm0
    vsubsd  (%r8,%r13,8), %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r9,%r13,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r13,8)
    incq    %r13
    cmpq    $5, %r13
    jl      .Lvisc_loop

.Lsave_prev_only:
    /* prevR <- curR (7 doubles, scalar copies: safe, no overlap issues) */
    vmovsd  CURR+0(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+0(%rbp)
    vmovsd  CURR+8(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+8(%rbp)
    vmovsd  CURR+16(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+16(%rbp)
    vmovsd  CURR+24(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+24(%rbp)
    vmovsd  CURR+32(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+32(%rbp)
    vmovsd  CURR+40(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+40(%rbp)
    vmovsd  CURR+48(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+48(%rbp)

    movq    F_C(%rbp), %rax
    incq    %rax
    movq    %rax, F_C(%rbp)
    cmpq    F_N(%rbp), %rax
    jle     .Lcell_loop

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

/* ---------------- constants ---------------- */
    .section .rodata
    .align  16
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
    .align  8
.LCone:     .double 1.0
.LC1e99:    .double 1e-99
.LC1e36:    .double 1e-36
.LCp85:     .double 0.85
.LCp75:     .double 0.75
.LCr10:     .double 10.0
.LCr2:      .double 2.0
.LC1312:    .double 1.0833333333333333
.LCqtr:     .double 0.25
.LChalf:    .double 0.5
.LCsixth:   .double 0.16666666666666666
.LCd1:      .double 0.1
.LCd2:      .double 0.6
.LCd3:      .double 0.3
.LCthree:   .double 3.0
.LCfour:    .double 4.0
.LCfive:    .double 5.0
.LCseven:   .double 7.0
.LCeleven:  .double 11.0

    .section .note.GNU-stack,"",@progbits
