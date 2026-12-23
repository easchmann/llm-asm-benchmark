/* spark_faceflux: x86-64 SysV, AVX/AVX2 (no AVX-512)
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Registers on entry:
 *   rdi = n
 *   rsi = q
 *   rdx = shock
 *   rcx = hybrid
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *   stack: 8(%rsp) = flux
 *
 * Strategy: we need, for each face f in 0..n, L = right[f-1], R = left[f].
 * right/left are computed per cell c = -1..n. We walk c from -1 to n keeping
 * the previous cell's "right" state in a small buffer, so at cell c we have
 * L = right[c-1] and R = left[c], giving face f = c. Faces 0..n correspond
 * to c = 0..n. For c = -1 we only compute (and save) right[-1].
 */

    .section .rodata
    .align 8
.LC_one:        .double 1.0
.LC_zero:       .double 0.0
.LC_1e99:       .double 1e-99
.LC_1e36:       .double 1e-36
.LC_p85:        .double 0.85
.LC_p75:        .double 0.75
.LC_p25:        .double 0.25
.LC_r10:        .double 10.0            /* 1/(0.85-0.75) */
.LC_r2:         .double 2.0             /* 1/(0.75-0.25) */
.LC_13_12:      .double 1.0833333333333333333333  /* 13/12 */
.LC_quarter:    .double 0.25
.LC_half:       .double 0.5
.LC_sixth:      .double 0.16666666666666666666667
.LC_d1r:        .double 0.1
.LC_d2:         .double 0.6
.LC_d3r:        .double 0.3
.LC_two:        .double 2.0
.LC_four:       .double 4.0
.LC_three:      .double 3.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_five:       .double 5.0

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---- Stack frame layout (relative to %rbp) ----
 *  -8   : flux pointer
 *  -16  : n
 *  -24  : q
 *  -32  : shock
 *  -40  : hybrid
 *  -48  : tiny
 *  -56  : smalldens
 *  -64  : smallpres
 *  -72  : cvisc
 *  -80  : current cell index c
 *  -88  : scratch
 *  -96  : scratch
 * -160  : prevR[7]  (right state of cell c-1)   (7*8 = 56 bytes, at -160..-104)
 * -224  : curR[7]   (right state of cell c)
 * -288  : curL[7]   (left state of cell c)
 * -352  : FL[5], UL[5]  -> use -352 for FL (40), -392 for UL (40)
 * -456  : FR[5] (40)
 * -496  : UR[5] (40)
 * -560  : Fout[5] (40)
 * -600  : misc doubles
 */

#define OFF_FLUXP     -8
#define OFF_N        -16
#define OFF_Q        -24
#define OFF_SHOCK    -32
#define OFF_HYB      -40
#define OFF_TINY     -48
#define OFF_SDENS    -56
#define OFF_SPRES    -64
#define OFF_CVISC    -72
#define OFF_C        -80
#define OFF_FLATC    -88
#define OFF_TMP0     -96
#define OFF_TMP1    -104
#define PREVR       -168
#define CURR        -232
#define CURL        -296
#define FL          -360
#define UL          -400
#define FR          -440
#define UR          -480
#define FOUT        -520
#define OFF_SL      -528
#define OFF_SR      -536
#define OFF_TMP2    -544
#define OFF_TMP3    -552
#define OFF_TMP4    -560

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $704, %rsp

    /* save args */
    movq    %rdi, OFF_N(%rbp)
    movq    %rsi, OFF_Q(%rbp)
    movq    %rdx, OFF_SHOCK(%rbp)
    movq    %rcx, OFF_HYB(%rbp)
    vmovsd  %xmm0, OFF_TINY(%rbp)
    vmovsd  %xmm1, OFF_SDENS(%rbp)
    vmovsd  %xmm2, OFF_SPRES(%rbp)
    vmovsd  %xmm3, OFF_CVISC(%rbp)
    movq    16(%rbp), %rax              /* flux (after pushq rbp, ret addr at 8) */
    movq    %rax, OFF_FLUXP(%rbp)

    /* c = -1 */
    movq    $-1, OFF_C(%rbp)

.Lcell_loop:
    movq    OFF_C(%rbp), %rbx           /* rbx = c */

    /* ================= STEP 1: flattening coefficient flat[c] ============= */
    /* m = 1 */
    vmovsd  .LC_one(%rip), %xmm15       /* xmm15 = m */
    leaq    -1(%rbx), %r12              /* j = c-1 */
    movq    $3, %r13                    /* loop count */

.Lflat_j:
    /* pointer to cell j: q + 7*8*(j+4) = q + 56*(j+4) */
    movq    OFF_Q(%rbp), %rsi
    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rax, %rsi                  /* rsi -> cell j base */

    /* d1 = |p[j+1] - p[j-1]|  ; p offset 4*8 = 32 */
    vmovsd  88(%rsi), %xmm0             /* p[j+1] = 56+32 */
    vsubsd  -24(%rsi), %xmm0, %xmm0     /* - p[j-1] = -56+32 = -24 */
    vandpd  .LC_absmask(%rip), %xmm0, %xmm0
    /* xmm0 = d1 */

    /* d2 = |p[j+2] - p[j-2]| ; p[j+2] = 112+32=144 ; p[j-2] = -112+32=-80 */
    vmovsd  144(%rsi), %xmm1
    vsubsd  -80(%rsi), %xmm1, %xmm1
    vandpd  .LC_absmask(%rip), %xmm1, %xmm1
    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  .LC_1e99(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2         /* xmm2 = beta */

    /* z = d1 / (gamma[j]*p[j]) ; gamma offset 40, p offset 32 */
    vmovsd  40(%rsi), %xmm3
    vmulsd  32(%rsi), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3         /* xmm3 = z */

    /* g = max(0, min(1, (0.85 - beta)*10)) */
    vmovsd  .LC_p85(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vmulsd  .LC_r10(%rip), %xmm4, %xmm4
    vminsd  .LC_one(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4         /* xmm4 = g */

    /* if u[j+1] < u[j-1] : g = max(g, min(1,(0.75-z)*2)) else g = 1 */
    vmovsd  64(%rsi), %xmm6             /* u[j+1] = 56+8 */
    vmovsd  -48(%rsi), %xmm7            /* u[j-1] = -56+8 */
    vcomisd %xmm7, %xmm6                /* compare u[j+1] vs u[j-1] */
    jb      .Lflat_lt
    vmovsd  .LC_one(%rip), %xmm4
    jmp     .Lflat_done_g
.Lflat_lt:
    vmovsd  .LC_p75(%rip), %xmm8
    vsubsd  %xmm3, %xmm8, %xmm8
    vmulsd  .LC_r2(%rip), %xmm8, %xmm8
    vminsd  .LC_one(%rip), %xmm8, %xmm8
    vmaxsd  %xmm8, %xmm4, %xmm4
.Lflat_done_g:
    vminsd  %xmm4, %xmm15, %xmm15

    incq    %r12
    decq    %r13
    jnz     .Lflat_j

    vmovsd  %xmm15, OFF_FLATC(%rbp)     /* flat[c] */

    /* ================= STEP 2: face states (left/right) for cell c ======== */
    /* For k = 0..6 */
    xorq    %r13, %r13                  /* k */
.Lvar_loop:
    /* base pointer to cell c-2, variable k:
       q + 56*(c-2+4) + 8*k = q + 56*(c+2) + 8*k */
    movq    OFF_Q(%rbp), %rsi
    leaq    2(%rbx), %rax
    imulq   $56, %rax, %rax
    addq    %rax, %rsi
    leaq    (%rsi,%r13,8), %rsi         /* rsi -> s0 */

    vmovsd    (%rsi), %xmm0             /* s0 */
    vmovsd  56(%rsi), %xmm1             /* s1 */
    vmovsd 112(%rsi), %xmm2             /* s2 */
    vmovsd 168(%rsi), %xmm3             /* s3 */
    vmovsd 224(%rsi), %xmm4             /* s4 */

    /* b1 = 13/12*(s0 - 2 s1 + s2)^2 + 1/4*(s0 - 4 s1 + 3 s2)^2 */
    vmovsd  %xmm0, %xmm0, %xmm5
    vmovsd  .LC_two(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5         /* t = s0-2s1+s2 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5

    vmovsd  %xmm0, %xmm0, %xmm6
    vmovsd  .LC_four(%rip), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_three(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6         /* s0-4s1+3s2 */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5         /* xmm5 = b1 */

    /* b2 = 13/12*(s1 - 2 s2 + s3)^2 + 1/4*(s1 - s3)^2 */
    vmovsd  %xmm1, %xmm1, %xmm6
    vmovsd  .LC_two(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6         /* xmm6 = b2 */

    /* b3 = 13/12*(s2 - 2 s3 + s4)^2 + 1/4*(3 s2 - 4 s3 + s4)^2 */
    vmovsd  %xmm2, %xmm2, %xmm7
    vmovsd  .LC_two(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm7, %xmm7
    vmovsd  .LC_three(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  .LC_four(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC_quarter(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7         /* xmm7 = b3 */

    /* tau = |b1 - b3| */
    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  .LC_absmask(%rip), %xmm8, %xmm8   /* tau */

    /* ck = 1 + tau/(bk + 1e-36) */
    vmovsd  .LC_1e36(%rip), %xmm9
    vaddsd  %xmm9, %xmm5, %xmm10
    vdivsd  %xmm10, %xmm8, %xmm10
    vaddsd  .LC_one(%rip), %xmm10, %xmm10     /* c1 */
    vaddsd  %xmm9, %xmm6, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm11
    vaddsd  .LC_one(%rip), %xmm11, %xmm11     /* c2 */
    vaddsd  %xmm9, %xmm7, %xmm12
    vdivsd  %xmm12, %xmm8, %xmm12
    vaddsd  .LC_one(%rip), %xmm12, %xmm12     /* c3 */

    /* ---- right reconstruction ---- */
    vmulsd  .LC_d1r(%rip), %xmm10, %xmm5      /* a1 = 0.1*c1 */
    vmulsd  .LC_d2(%rip),  %xmm11, %xmm6      /* a2 = 0.6*c2 */
    vmulsd  .LC_d3r(%rip), %xmm12, %xmm7      /* a3 = 0.3*c3 */
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8               /* sum */
    vdivsd  %xmm8, %xmm5, %xmm5               /* w1 */
    vdivsd  %xmm8, %xmm6, %xmm6               /* w2 */
    vdivsd  %xmm8, %xmm7, %xmm7               /* w3 */

    /* p1 = (2 s0 - 7 s1 + 11 s2)/6 */
    vmovsd  .LC_two(%rip), %xmm8
    vmulsd  %xmm0, %xmm8, %xmm8
    vmovsd  .LC_seven(%rip), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vmovsd  .LC_eleven(%rip), %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  .LC_sixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm5, %xmm8, %xmm13              /* acc = w1*p1 */

    /* p2 = (-s1 + 5 s2 + 2 s3)/6 */
    vmovsd  .LC_five(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vsubsd  %xmm1, %xmm8, %xmm8
    vmovsd  .LC_two(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  .LC_sixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm13, %xmm13

    /* p3 = (2 s2 + 5 s3 - s4)/6 */
    vmovsd  .LC_two(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  .LC_five(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vsubsd  %xmm4, %xmm8, %xmm8
    vmulsd  .LC_sixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm13, %xmm13             /* xmm13 = r */

    /* ---- left reconstruction ---- */
    vmulsd  .LC_d3r(%rip), %xmm10, %xmm5      /* a1 = 0.3*c1 */
    vmulsd  .LC_d2(%rip),  %xmm11, %xmm6      /* a2 = 0.6*c2 */
    vmulsd  .LC_d1r(%rip), %xmm12, %xmm7      /* a3 = 0.1*c3 */
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5
    vdivsd  %xmm8, %xmm6, %xmm6
    vdivsd  %xmm8, %xmm7, %xmm7

    /* q1 = (-s0 + 5 s1 + 2 s2)/6 */
    vmovsd  .LC_five(%rip), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vsubsd  %xmm0, %xmm8, %xmm8
    vmovsd  .LC_two(%rip), %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  .LC_sixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm5, %xmm8, %xmm14              /* acc */

    /* q2 = (2 s1 + 5 s2 - s3)/6 */
    vmovsd  .LC_two(%rip), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vmovsd  .LC_five(%rip), %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vsubsd  %xmm3, %xmm8, %xmm8
    vmulsd  .LC_sixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm14, %xmm14

    /* q3 = (11 s2 - 7 s3 + 2 s4)/6 */
    vmovsd  .LC_eleven(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  .LC_seven(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vmovsd  .LC_two(%rip), %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  .LC_sixth(%rip), %xmm8, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm14, %xmm14             /* xmm14 = l */

    /* flatten: r = flat*r + (1-flat)*s2 ; l = flat*l + (1-flat)*s2 */
    vmovsd  OFF_FLATC(%rbp), %xmm9            /* flat */
    vmovsd  .LC_one(%rip), %xmm8
    vsubsd  %xmm9, %xmm8, %xmm8               /* 1-flat */
    vmulsd  %xmm2, %xmm8, %xmm8               /* (1-flat)*s2 */
    vmulsd  %xmm9, %xmm13, %xmm13
    vaddsd  %xmm8, %xmm13, %xmm13             /* r */
    vmulsd  %xmm9, %xmm14, %xmm14
    vaddsd  %xmm8, %xmm14, %xmm14             /* l */

    /* if (r - s2)*(s2 - l) <= 0 : r = s2, l = s2 */
    vsubsd  %xmm2, %xmm13, %xmm5
    vsubsd  %xmm14, %xmm2, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm7, %xmm7, %xmm7
    vcomisd %xmm7, %xmm5
    ja      .Lmono_ok
    vmovsd  %xmm2, %xmm2, %xmm13
    vmovsd  %xmm2, %xmm2, %xmm14
.Lmono_ok:
    /* store */
    leaq    CURR(%rbp), %rax
    vmovsd  %xmm13, (%rax,%r13,8)
    leaq    CURL(%rbp), %rax
    vmovsd  %xmm14, (%rax,%r13,8)

    incq    %r13
    cmpq    $7, %r13
    jl      .Lvar_loop

    /* clamp rho >= smalldens, p >= smallpres in curL and curR */
    vmovsd  OFF_SDENS(%rbp), %xmm0
    vmovsd  OFF_SPRES(%rbp), %xmm1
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

    /* if c == -1: just copy curR -> prevR and continue */
    cmpq    $-1, %rbx
    jne     .Lhave_face

    vmovupd CURR+0(%rbp), %ymm0
    vmovupd %ymm0, PREVR+0(%rbp)
    vmovupd CURR+24(%rbp), %ymm0
    vmovupd %ymm0, PREVR+24(%rbp)
    jmp     .Lnext_cell

.Lhave_face:
    /* ============ STEP 3: Riemann flux for face f = c, L=prevR, R=curL ==== */
    /* Check: if any of rho_L, rho_R, p_L, p_R > 0 and < tiny -> F = 0 */
    vmovsd  OFF_TINY(%rbp), %xmm15
    vxorpd  %xmm14, %xmm14, %xmm14
    movl    $0, %r14d                  /* flag: zero flux */

    vmovsd  PREVR+0(%rbp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     .Lchk1
    vcomisd %xmm15, %xmm0
    jae     .Lchk1
    movl    $1, %r14d
.Lchk1:
    vmovsd  PREVR+32(%rbp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     .Lchk2
    vcomisd %xmm15, %xmm0
    jae     .Lchk2
    movl    $1, %r14d
.Lchk2:
    vmovsd  CURL+0(%rbp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     .Lchk3
    vcomisd %xmm15, %xmm0
    jae     .Lchk3
    movl    $1, %r14d
.Lchk3:
    vmovsd  CURL+32(%rbp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     .Lchk4
    vcomisd %xmm15, %xmm0
    jae     .Lchk4
    movl    $1, %r14d
.Lchk4:
    testl   %r14d, %r14d
    jz      .Lriemann

    /* F = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+0(%rbp)
    vmovsd  %xmm0, FOUT+8(%rbp)
    vmovsd  %xmm0, FOUT+16(%rbp)
    vmovsd  %xmm0, FOUT+24(%rbp)
    vmovsd  %xmm0, FOUT+32(%rbp)
    jmp     .Lvisc

.Lriemann:
    /* Load L state: rho,u,v,w,p,gamma,re from PREVR */
    /* c_L = sqrt(gamma_L*p_L/rho_L) */
    vmovsd  PREVR+40(%rbp), %xmm0       /* gamma_L */
    vmulsd  PREVR+32(%rbp), %xmm0, %xmm0
    vdivsd  PREVR+0(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0         /* cL */
    vmovsd  %xmm0, OFF_TMP0(%rbp)       /* cL */

    vmovsd  CURL+40(%rbp), %xmm1
    vmulsd  CURL+32(%rbp), %xmm1, %xmm1
    vdivsd  CURL+0(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1         /* cR */
    vmovsd  %xmm1, OFF_TMP1(%rbp)

    /* SL = min(uL - cL, uR - cR) */
    vmovsd  PREVR+8(%rbp), %xmm2        /* uL */
    vsubsd  %xmm0, %xmm2, %xmm3
    vmovsd  CURL+8(%rbp), %xmm4         /* uR */
    vsubsd  %xmm1, %xmm4, %xmm5
    vminsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, OFF_SL(%rbp)
    /* SR = max(uL + cL, uR + cR) */
    vaddsd  %xmm0, %xmm2, %xmm3
    vaddsd  %xmm1, %xmm4, %xmm5
    vmaxsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, OFF_SR(%rbp)

    /* --- build UL, FL --- */
    leaq    PREVR(%rbp), %rsi
    leaq    UL(%rbp), %rdi
    leaq    FL(%rbp), %r8
    call_build_UF_L:
    /* inline: compute E = 0.5*rho*(u^2+v^2+w^2) + re */
    vmovsd  0(%rsi), %xmm0              /* rho */
    vmovsd  8(%rsi), %xmm1              /* u */
    vmovsd  16(%rsi), %xmm2             /* v */
    vmovsd  24(%rsi), %xmm3             /* w */
    vmovsd  32(%rsi), %xmm4             /* p */
    vmovsd  48(%rsi), %xmm5             /* re */
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmulsd  .LC_half(%rip), %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6         /* E */
    /* UL */
    vmovsd  %xmm0, 0(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm7         /* rho*u */
    vmovsd  %xmm7, 8(%rdi)
    vmulsd  %xmm2, %xmm0, %xmm8
    vmovsd  %xmm8, 16(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm9
    vmovsd  %xmm9, 24(%rdi)
    vmovsd  %xmm6, 32(%rdi)
    /* FL */
    vmovsd  %xmm7, 0(%r8)               /* rho*u */
    vmulsd  %xmm1, %xmm7, %xmm10        /* rho*u*u */
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r8)
    vmulsd  %xmm2, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%r8)
    vmulsd  %xmm3, %xmm7, %xmm10
    vmovsd  %xmm10, 24(%r8)
    vaddsd  %xmm4, %xmm6, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r8)
    vmovsd  %xmm6, OFF_TMP2(%rbp)       /* EL */

    /* --- build UR, FR --- */
    leaq    CURL(%rbp), %rsi
    leaq    UR(%rbp), %rdi
    leaq    FR(%rbp), %r8
    vmovsd  0(%rsi), %xmm0
    vmovsd  8(%rsi), %xmm1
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
    vmulsd  .LC_half(%rip), %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6         /* ER */
    vmovsd  %xmm0, 0(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm7
    vmovsd  %xmm7, 8(%rdi)
    vmulsd  %xmm2, %xmm0, %xmm8
    vmovsd  %xmm8, 16(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm9
    vmovsd  %xmm9, 24(%rdi)
    vmovsd  %xmm6, 32(%rdi)
    vmovsd  %xmm7, 0(%r8)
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
    vmovsd  %xmm6, OFF_TMP3(%rbp)       /* ER */

    /* decide branch: hybrid && (shock[f-1] || shock[f]) */
    movq    OFF_HYB(%rbp), %rax
    testq   %rax, %rax
    jz      .Lhll_no
    /* shock of cell f-1 -> shock[(f-1)+1] = shock[f] ; cell f -> shock[f+1] */
    movq    OFF_SHOCK(%rbp), %rsi
    movq    (%rsi,%rbx,8), %rax         /* shock[f] = shock of cell f-1 */
    testq   %rax, %rax
    jnz     .Lhll_yes
    movq    8(%rsi,%rbx,8), %rax        /* shock[f+1] = shock of cell f */
    testq   %rax, %rax
    jnz     .Lhll_yes
.Lhll_no:
    jmp     .Lhllc_path

.Lhll_yes:
    /* HLL: F = FL if SL>0 ; FR if SR<0 ; else (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL) */
    vmovsd  OFF_SL(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    ja      .Lcopy_FL
    vmovsd  OFF_SR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jb      .Lcopy_FR

    /* mixed */
    vmovsd  OFF_SL(%rbp), %xmm8         /* SL */
    vmovsd  OFF_SR(%rbp), %xmm9         /* SR */
    vsubsd  %xmm8, %xmm9, %xmm10        /* SR-SL */
    vmulsd  %xmm8, %xmm9, %xmm11        /* SR*SL */
    xorq    %r13, %r13
.Lhll_loop:
    leaq    FL(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0         /* SR*FL */
    leaq    FR(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1         /* SL*FR */
    vsubsd  %xmm1, %xmm0, %xmm0
    leaq    UR(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm2
    leaq    UL(%rbp), %rax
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

.Lcopy_FL:
    vmovsd  FL+0(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+0(%rbp)
    vmovsd  FL+8(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+8(%rbp)
    vmovsd  FL+16(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+16(%rbp)
    vmovsd  FL+24(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+24(%rbp)
    vmovsd  FL+32(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+32(%rbp)
    jmp     .Lvisc

.Lcopy_FR:
    vmovsd  FR+0(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+0(%rbp)
    vmovsd  FR+8(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+8(%rbp)
    vmovsd  FR+16(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+16(%rbp)
    vmovsd  FR+24(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+24(%rbp)
    vmovsd  FR+32(%rbp), %xmm0
    vmovsd  %xmm0, FOUT+32(%rbp)
    jmp     .Lvisc

.Lhllc_path:
    /* if SL >= 0: F = FL */
    vmovsd  OFF_SL(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    jae     .Lcopy_FL

    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
            / (rhoR*(SR-uR) - rhoL*(SL-uL))  */
    vmovsd  OFF_SL(%rbp), %xmm8          /* SL */
    vmovsd  OFF_SR(%rbp), %xmm9          /* SR */
    vmovsd  CURL+0(%rbp), %xmm0          /* rhoR */
    vmovsd  CURL+8(%rbp), %xmm1          /* uR */
    vsubsd  %xmm1, %xmm9, %xmm2          /* SR-uR */
    vmovsd  PREVR+0(%rbp), %xmm3         /* rhoL */
    vmovsd  PREVR+8(%rbp), %xmm4         /* uL */
    vsubsd  %xmm4, %xmm8, %xmm5          /* SL-uL */

    vmulsd  %xmm0, %xmm2, %xmm6          /* rhoR*(SR-uR) */
    vmulsd  %xmm3, %xmm5, %xmm7          /* rhoL*(SL-uL) */
    vmovsd  %xmm7, OFF_TMP4(%rbp)        /* save rhoL*(SL-uL) */

    vmulsd  %xmm1, %xmm6, %xmm10         /* rhoR*uR*(SR-uR) */
    vmulsd  %xmm4, %xmm7, %xmm11         /* rhoL*uL*(SL-uL) */
    vsubsd  %xmm11, %xmm10, %xmm10
    vaddsd  PREVR+32(%rbp), %xmm10, %xmm10
    vsubsd  CURL+32(%rbp), %xmm10, %xmm10
    vsubsd  %xmm7, %xmm6, %xmm12         /* denom */
    vdivsd  %xmm12, %xmm10, %xmm10       /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    vmovsd  OFF_TMP4(%rbp), %xmm13
    vsubsd  %xmm4, %xmm10, %xmm14
    vmulsd  %xmm14, %xmm13, %xmm13
    vaddsd  PREVR+32(%rbp), %xmm13, %xmm13   /* ps */

    /* qs in xmm10, ps in xmm13 */
    vmovsd  %xmm10, OFF_TMP0(%rbp)       /* qs */
    vmovsd  %xmm13, OFF_TMP1(%rbp)       /* ps */

    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm10
    jae     .Lstar_L
    vmovsd  OFF_SR(%rbp), %xmm0
    vcomisd %xmm1, %xmm0
    jae     .Lstar_R
    jmp     .Lcopy_FR

.Lstar_L:
    leaq    PREVR(%rbp), %r15            /* K state */
    leaq    UL(%rbp), %r14               /* U_K */
    leaq    FL(%rbp), %r12               /* F_K */
    vmovsd  OFF_SL(%rbp), %xmm15         /* S */
    vmovsd  OFF_TMP2(%rbp), %xmm0        /* E_K = EL */
    vmovsd  %xmm0, OFF_TMP4(%rbp)
    jmp     .Lstar_common

.Lstar_R:
    leaq    CURL(%rbp), %r15
    leaq    UR(%rbp), %r14
    leaq    FR(%rbp), %r12
    vmovsd  OFF_SR(%rbp), %xmm15
    vmovsd  OFF_TMP3(%rbp), %xmm0        /* ER */
    vmovsd  %xmm0, OFF_TMP4(%rbp)

.Lstar_common:
    /* d = S - qs ; fac = rho_K*(S - u_K)/d */
    vmovsd  OFF_TMP0(%rbp), %xmm10       /* qs */
    vsubsd  %xmm10, %xmm15, %xmm11       /* d */
    vmovsd  0(%r15), %xmm0               /* rho_K */
    vmovsd  8(%r15), %xmm1               /* u_K */
    vsubsd  %xmm1, %xmm15, %xmm2         /* S - u_K */
    vdivsd  %xmm11, %xmm2, %xmm3         /* (S-u_K)/d */
    vmulsd  %xmm0, %xmm3, %xmm4          /* fac = rho_K*(S-u_K)/d */

    /* Us0 = fac */
    vmovsd  %xmm4, %xmm4, %xmm5
    /* Us1 = fac*qs */
    vmulsd  %xmm10, %xmm4, %xmm6
    /* Us2 = rho_K*v_K*(S-u_K)/d = fac * v_K */
    vmovsd  16(%r15), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    /* Us3 = fac * w_K */
    vmovsd  24(%r15), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    /* Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
    vmovsd  OFF_TMP4(%rbp), %xmm9        /* E_K */
    vmulsd  %xmm3, %xmm9, %xmm9          /* E_K*(S-u)/d */
    vmovsd  OFF_TMP1(%rbp), %xmm12       /* ps */
    vmulsd  %xmm10, %xmm12, %xmm12       /* ps*qs */
    vmovsd  32(%r15), %xmm13             /* p_K */
    vmulsd  %xmm1, %xmm13, %xmm13        /* p_K*u_K */
    vsubsd  %xmm13, %xmm12, %xmm12
    vdivsd  %xmm11, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm9, %xmm9

    /* F = F_K + S*(Us - U_K) */
    vmovsd  0(%r14), %xmm0
    vsubsd  %xmm0, %xmm5, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  0(%r12), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+0(%rbp)

    vmovsd  8(%r14), %xmm0
    vsubsd  %xmm0, %xmm6, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  8(%r12), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+8(%rbp)

    vmovsd  16(%r14), %xmm0
    vsubsd  %xmm0, %xmm7, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  16(%r12), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+16(%rbp)

    vmovsd  24(%r14), %xmm0
    vsubsd  %xmm0, %xmm8, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  24(%r12), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+24(%rbp)

    vmovsd  32(%r14), %xmm0
    vsubsd  %xmm0, %xmm9, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  32(%r12), %xmm0, %xmm0
    vmovsd  %xmm0, FOUT+32(%rbp)

.Lvisc:
    /* ============ STEP 4: artificial viscosity ============ */
    /* A = cell f-1 = cell c-1 ; B = cell f = cell c, from q */
    movq    OFF_Q(%rbp), %rsi
    leaq    3(%rbx), %rax               /* (c-1)+4 */
    imulq   $56, %rax, %rax
    addq    %rax, %rsi                  /* -> cell A */
    /* cell B at rsi+56 */

    /* nu = cvisc * max(-(uB - uA), 0) */
    vmovsd  8(%rsi), %xmm0              /* uA */
    vmovsd  64(%rsi), %xmm1             /* uB */
    vsubsd  %xmm1, %xmm0, %xmm2         /* uA - uB = -(uB-uA) */
    vxorpd  %xmm3, %xmm3, %xmm3
    vmaxsd  %xmm3, %xmm2, %xmm2
    vmulsd  OFF_CVISC(%rbp), %xmm2, %xmm2  /* nu */

    /* C_A */
    vmovsd  0(%rsi), %xmm4              /* rhoA */
    vmovsd  8(%rsi), %xmm5              /* uA */
    vmovsd  16(%rsi), %xmm6             /* vA */
    vmovsd  24(%rsi), %xmm7             /* wA */
    vmovsd  48(%rsi), %xmm8             /* reA */
    vmulsd  %xmm5, %xmm5, %xmm9
    vmulsd  %xmm6, %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm7, %xmm7, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  .LC_half(%rip), %xmm9, %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9         /* CA4 */
    vmulsd  %xmm4, %xmm5, %xmm5         /* CA1 */
    vmulsd  %xmm4, %xmm6, %xmm6         /* CA2 */
    vmulsd  %xmm4, %xmm7, %xmm7         /* CA3 */
    /* xmm4=CA0, xmm5,6,7, xmm9 */

    /* C_B */
    vmovsd  56(%rsi), %xmm10            /* rhoB */
    vmovsd  64(%rsi), %xmm11
    vmovsd  72(%rsi), %xmm12
    vmovsd  80(%rsi), %xmm13
    vmovsd  104(%rsi), %xmm14           /* reB */
    vmulsd  %xmm11, %xmm11, %xmm15
    vmovsd  %xmm15, OFF_TMP2(%rbp)
    vmulsd  %xmm12, %xmm12, %xmm15
    vaddsd  OFF_TMP2(%rbp), %xmm15, %xmm15
    vmovsd  %xmm15, OFF_TMP2(%rbp)
    vmulsd  %xmm13, %xmm13, %xmm15
    vaddsd  OFF_TMP2(%rbp), %xmm15, %xmm15
    vmulsd  .LC_half(%rip), %xmm15, %xmm15
    vmulsd  %xmm10, %xmm15, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15      /* CB4 */
    vmulsd  %xmm10, %xmm11, %xmm11      /* CB1 */
    vmulsd  %xmm10, %xmm12, %xmm12
    vmulsd  %xmm10, %xmm13, %xmm13

    /* flux = FOUT + nu*(CA - CB) */
    movq    OFF_FLUXP(%rbp), %rdi
    leaq    (%rbx,%rbx,4), %rax         /* 5*f */
    leaq    (%rdi,%rax,8), %rdi

    vsubsd  %xmm10, %xmm4, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  FOUT+0(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rdi)

    vsubsd  %xmm11, %xmm5, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  FOUT+8(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi)

    vsubsd  %xmm12, %xmm6, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  FOUT+16(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rdi)

    vsubsd  %xmm13, %xmm7, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  FOUT+24(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rdi)

    vsubsd  %xmm15, %xmm9, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  FOUT+32(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rdi)

    /* prevR <- curR */
    vmovupd CURR+0(%rbp), %ymm0
    vmovupd %ymm0, PREVR+0(%rbp)
    vmovupd CURR+24(%rbp), %ymm0
    vmovupd %ymm0, PREVR+24(%rbp)

.Lnext_cell:
    movq    OFF_C(%rbp), %rax
    incq    %rax
    movq    %rax, OFF_C(%rbp)
    cmpq    OFF_N(%rbp), %rax
    jle     .Lcell_loop

    vzeroupper
    addq    $704, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
