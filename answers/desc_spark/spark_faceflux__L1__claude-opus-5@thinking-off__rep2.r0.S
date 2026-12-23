/* spark_faceflux: x86-64 (SSE2/AVX) implementation
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Args: rdi=n, rsi=q, rdx=shock, rcx=hybrid,
 *       xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc,
 *       stack: flux
 *
 * Strategy: single pass over cells c = -1 .. n.  For each cell we compute the
 * flattening coefficient and the WENO-Z left/right face states (7 vars), and
 * keep the previous cell's "right" state to form a face with the current
 * cell's "left" state.  Face f is formed from right[f-1] and left[f], so
 * after processing cell c we can emit face c (for c >= 0).
 *
 * Scratch is allocated on the stack.
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

/* ---- stack frame layout (relative to rbp) ----
 *  -8   : n
 *  -16  : q
 *  -24  : shock
 *  -32  : hybrid
 *  -40  : flux
 *  -48  : tiny
 *  -56  : smalldens
 *  -64  : smallpres
 *  -72  : cvisc
 *  -80  : loop counter c
 *  -88  : scratch
 * -160  : curL[7]   (left state of current cell)   (offset -160 .. -104)
 * -232  : curR[7]   (right state of current cell)
 * -304  : prevR[7]  (right state of previous cell)
 * -384  : FL[5] / scratch flux accumulation
 * -464  : FR[5]
 * -544  : UL[5]
 * -624  : UR[5]
 * -704  : Fout[5]
 * -768  : misc doubles
 */

#define V_N        -8
#define V_Q        -16
#define V_SHOCK    -24
#define V_HYBRID   -32
#define V_FLUX     -40
#define V_TINY     -48
#define V_SMLD     -56
#define V_SMLP     -64
#define V_CVISC    -72
#define V_C        -80
#define V_TMP0     -88
#define V_TMP1     -96
#define V_FLAT     -104

#define CURL       -176
#define CURR       -248
#define PREVR      -320
#define FLXL       -392
#define FLXR       -464
#define UUL        -536
#define UUR        -608
#define FOUT       -680
#define V_TMP2     -688
#define V_TMP3     -696
#define V_TMP4     -704
#define V_SL       -712
#define V_SR       -720
#define V_EL       -728
#define V_ER       -736
#define V_QS       -744
#define V_PS       -752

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

        movq    %rdi, V_N(%rbp)
        movq    %rsi, V_Q(%rbp)
        movq    %rdx, V_SHOCK(%rbp)
        movq    %rcx, V_HYBRID(%rbp)
        movq    16(%rbp), %rax          /* flux */
        movq    %rax, V_FLUX(%rbp)
        vmovsd  %xmm0, V_TINY(%rbp)
        vmovsd  %xmm1, V_SMLD(%rbp)
        vmovsd  %xmm2, V_SMLP(%rbp)
        vmovsd  %xmm3, V_CVISC(%rbp)

        movq    $-1, V_C(%rbp)          /* c = -1 */

/* ===================== main loop over cells c = -1 .. n ================= */
.Lcell_loop:
        movq    V_C(%rbp), %rbx         /* c */

/* ---------------- step 1: flattening coefficient flat[c] --------------- */
        /* m = 1.0 */
        vmovsd  .LC_one(%rip), %xmm15   /* m */

        leaq    -1(%rbx), %r12          /* j = c-1 */
        movq    $3, %r13                /* 3 iterations */

.Lflat_loop:
        /* base pointer for cell j : q + 7*(j+4) */
        movq    %r12, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        shlq    $3, %rax
        addq    V_Q(%rbp), %rax
        movq    %rax, %r14              /* &q[cell j][0] */

        /* d1 = |p[j+1] - p[j-1]| ; p offset = 4*8 = 32, cell stride = 56 */
        vmovsd  (56+32)(%r14), %xmm0
        vsubsd  (-56+32)(%r14), %xmm0, %xmm0
        vandpd  .LC_absmask(%rip), %xmm0, %xmm0  /* d1 */
        /* d2 = |p[j+2] - p[j-2]| */
        vmovsd  (112+32)(%r14), %xmm1
        vsubsd  (-112+32)(%r14), %xmm1, %xmm1
        vandpd  .LC_absmask(%rip), %xmm1, %xmm1  /* d2 */

        /* beta = d1 / max(d2, 1e-99) */
        vmaxsd  .LC_1em99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2     /* beta */

        /* z = d1 / (gamma[j]*p[j]) */
        vmovsd  40(%r14), %xmm3         /* gamma */
        vmulsd  32(%r14), %xmm3, %xmm3  /* gamma*p */
        vdivsd  %xmm3, %xmm0, %xmm3     /* z */

        /* g = max(0, min(1, (0.85-beta)/0.10)) */
        vmovsd  .LC_p85(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vmulsd  .LC_inv010(%rip), %xmm4, %xmm4
        vminsd  .LC_one(%rip), %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4     /* g */

        /* if u[j+1] < u[j-1]: g = max(g, min(1,(0.75-z)/0.5)) else g = 1 */
        vmovsd  (56+8)(%r14), %xmm6     /* u[j+1] */
        vmovsd  (-56+8)(%r14), %xmm7    /* u[j-1] */
        vcmpltsd %xmm7, %xmm6, %xmm8    /* mask: u[j+1] < u[j-1] */

        vmovsd  .LC_p75(%rip), %xmm9
        vsubsd  %xmm3, %xmm9, %xmm9
        vmulsd  .LC_inv050(%rip), %xmm9, %xmm9
        vminsd  .LC_one(%rip), %xmm9, %xmm9
        vmaxsd  %xmm9, %xmm4, %xmm9     /* candidate when true */

        vmovsd  .LC_one(%rip), %xmm10   /* candidate when false */
        vblendvpd %xmm8, %xmm9, %xmm10, %xmm9
        vminsd  %xmm9, %xmm15, %xmm15   /* m = min(m, g) */

        incq    %r12
        decq    %r13
        jnz     .Lflat_loop

        vmovsd  %xmm15, V_FLAT(%rbp)

/* ---------------- step 2: WENO face states for cell c ----------------- */
        /* base of cell c */
        movq    V_C(%rbp), %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        shlq    $3, %rax
        addq    V_Q(%rbp), %rax
        movq    %rax, %r14              /* &q[cell c][0] */

        xorq    %r13, %r13              /* k = 0 */
.Lvar_loop:
        /* s0..s4 = q[cell c-2+i][k] */
        movq    %r13, %rax
        shlq    $3, %rax
        leaq    (%r14,%rax), %r15       /* &q[cell c][k] */

        vmovsd  -112(%r15), %xmm0       /* s0 */
        vmovsd  -56(%r15), %xmm1        /* s1 */
        vmovsd  (%r15), %xmm2           /* s2 */
        vmovsd  56(%r15), %xmm3         /* s3 */
        vmovsd  112(%r15), %xmm4        /* s4 */

        /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
        vmovsd  %xmm0, %xmm0, %xmm5
        vmovsd  .LC_two(%rip), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5     /* t = s0-2s1+s2 */
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC_13_12(%rip), %xmm5, %xmm5

        vmovsd  %xmm0, %xmm0, %xmm6
        vmovsd  .LC_four(%rip), %xmm7
        vmulsd  %xmm1, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vmovsd  .LC_three(%rip), %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5     /* b1 -> xmm5 */

        /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
        vmovsd  %xmm1, %xmm1, %xmm6
        vmovsd  .LC_two(%rip), %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
        vmovsd  %xmm1, %xmm1, %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6     /* b2 -> xmm6 */

        /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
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
        vaddsd  %xmm8, %xmm7, %xmm7     /* b3 -> xmm7 */

        /* tau = |b1 - b3| */
        vmovsd  %xmm5, %xmm5, %xmm8
        vsubsd  %xmm7, %xmm8, %xmm8
        vandpd  .LC_absmask(%rip), %xmm8, %xmm8  /* tau */

        /* ck = 1 + tau/(bk + 1e-36) */
        vmovsd  .LC_1em36(%rip), %xmm9
        vaddsd  %xmm9, %xmm5, %xmm10
        vdivsd  %xmm10, %xmm8, %xmm10
        vaddsd  .LC_one(%rip), %xmm10, %xmm10   /* c1 */
        vaddsd  %xmm9, %xmm6, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm11
        vaddsd  .LC_one(%rip), %xmm11, %xmm11   /* c2 */
        vaddsd  %xmm9, %xmm7, %xmm12
        vdivsd  %xmm12, %xmm8, %xmm12
        vaddsd  .LC_one(%rip), %xmm12, %xmm12   /* c3 */

        /* ---- right reconstruction ---- */
        vmulsd  .LC_p1(%rip), %xmm10, %xmm13    /* a1 = 0.1*c1 */
        vmulsd  .LC_p6(%rip), %xmm11, %xmm14    /* a2 = 0.6*c2 */
        vmulsd  .LC_p3(%rip), %xmm12, %xmm15    /* a3 = 0.3*c3 */
        vaddsd  %xmm14, %xmm13, %xmm9
        vaddsd  %xmm15, %xmm9, %xmm9            /* sum */
        vdivsd  %xmm9, %xmm13, %xmm13           /* w1 */
        vdivsd  %xmm9, %xmm14, %xmm14           /* w2 */
        vdivsd  %xmm9, %xmm15, %xmm15           /* w3 */

        /* p1 = (2s0 - 7s1 + 11s2)/6 */
        vmovsd  .LC_two(%rip), %xmm9
        vmulsd  %xmm0, %xmm9, %xmm9
        vmovsd  .LC_seven(%rip), %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8
        vsubsd  %xmm8, %xmm9, %xmm9
        vmovsd  .LC_eleven(%rip), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm9, %xmm9
        vmulsd  .LC_inv6(%rip), %xmm9, %xmm9
        vmulsd  %xmm13, %xmm9, %xmm9            /* w1*p1 */

        /* p2 = (-s1 + 5s2 + 2s3)/6 */
        vmovsd  .LC_five(%rip), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8
        vsubsd  %xmm1, %xmm8, %xmm8
        vmovsd  .LC_two(%rip), %xmm7
        vmulsd  %xmm3, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8
        vmulsd  .LC_inv6(%rip), %xmm8, %xmm8
        vmulsd  %xmm14, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm9, %xmm9

        /* p3 = (2s2 + 5s3 - s4)/6 */
        vmovsd  .LC_two(%rip), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8
        vmovsd  .LC_five(%rip), %xmm7
        vmulsd  %xmm3, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8
        vsubsd  %xmm4, %xmm8, %xmm8
        vmulsd  .LC_inv6(%rip), %xmm8, %xmm8
        vmulsd  %xmm15, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm9, %xmm9             /* r (raw) */
        vmovsd  %xmm9, V_TMP0(%rbp)

        /* ---- left reconstruction ---- */
        vmulsd  .LC_p3(%rip), %xmm10, %xmm13    /* a1 = 0.3*c1 */
        vmulsd  .LC_p6(%rip), %xmm11, %xmm14
        vmulsd  .LC_p1(%rip), %xmm12, %xmm15
        vaddsd  %xmm14, %xmm13, %xmm9
        vaddsd  %xmm15, %xmm9, %xmm9
        vdivsd  %xmm9, %xmm13, %xmm13
        vdivsd  %xmm9, %xmm14, %xmm14
        vdivsd  %xmm9, %xmm15, %xmm15

        /* q1 = (-s0 + 5s1 + 2s2)/6 */
        vmovsd  .LC_five(%rip), %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8
        vsubsd  %xmm0, %xmm8, %xmm8
        vmovsd  .LC_two(%rip), %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8
        vmulsd  .LC_inv6(%rip), %xmm8, %xmm8
        vmulsd  %xmm13, %xmm8, %xmm9

        /* q2 = (2s1 + 5s2 - s3)/6 */
        vmovsd  .LC_two(%rip), %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8
        vmovsd  .LC_five(%rip), %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8
        vsubsd  %xmm3, %xmm8, %xmm8
        vmulsd  .LC_inv6(%rip), %xmm8, %xmm8
        vmulsd  %xmm14, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm9, %xmm9

        /* q3 = (11s2 - 7s3 + 2s4)/6 */
        vmovsd  .LC_eleven(%rip), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8
        vmovsd  .LC_seven(%rip), %xmm7
        vmulsd  %xmm3, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm8, %xmm8
        vmovsd  .LC_two(%rip), %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8
        vmulsd  .LC_inv6(%rip), %xmm8, %xmm8
        vmulsd  %xmm15, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm9, %xmm9             /* l (raw) */

        /* flatten: r = flat*r + (1-flat)*s2 ; l likewise */
        vmovsd  V_FLAT(%rbp), %xmm10
        vmovsd  .LC_one(%rip), %xmm11
        vsubsd  %xmm10, %xmm11, %xmm11          /* 1-flat */
        vmulsd  %xmm2, %xmm11, %xmm11           /* (1-flat)*s2 */

        vmovsd  V_TMP0(%rbp), %xmm12
        vmulsd  %xmm10, %xmm12, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12          /* r */
        vmulsd  %xmm10, %xmm9, %xmm9
        vaddsd  %xmm11, %xmm9, %xmm9            /* l */

        /* monotonicity: if (r-s2)*(s2-l) <= 0 -> r = l = s2 */
        vmovsd  %xmm12, %xmm12, %xmm13
        vsubsd  %xmm2, %xmm13, %xmm13           /* r - s2 */
        vmovsd  %xmm2, %xmm2, %xmm14
        vsubsd  %xmm9, %xmm14, %xmm14           /* s2 - l */
        vmulsd  %xmm14, %xmm13, %xmm13
        vxorpd  %xmm14, %xmm14, %xmm14
        vcmplesd %xmm14, %xmm13, %xmm13         /* mask: prod <= 0 */
        vblendvpd %xmm13, %xmm2, %xmm12, %xmm12 /* r */
        vblendvpd %xmm13, %xmm2, %xmm9, %xmm9   /* l */

        /* store to curR[k], curL[k] */
        movq    %r13, %rax
        shlq    $3, %rax
        leaq    CURR(%rbp), %rcx
        vmovsd  %xmm12, (%rcx,%rax)
        leaq    CURL(%rbp), %rcx
        vmovsd  %xmm9, (%rcx,%rax)

        incq    %r13
        cmpq    $7, %r13
        jl      .Lvar_loop

        /* floors: rho = max(rho, smalldens), p = max(p, smallpres) */
        vmovsd  V_SMLD(%rbp), %xmm0
        vmovsd  V_SMLP(%rbp), %xmm1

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

/* ------------- steps 3+4: emit face f = c (only when c >= 0) ----------- */
        movq    V_C(%rbp), %rbx
        testq   %rbx, %rbx
        js      .Lno_face

        /* L = prevR (cell c-1 right), R = curL (cell c left) */

        /* zero-flux test: any of rhoL,rhoR,pL,pR in (0, tiny) */
        vmovsd  V_TINY(%rbp), %xmm7
        vxorpd  %xmm6, %xmm6, %xmm6
        xorl    %r8d, %r8d              /* flag */

        vmovsd  PREVR+0(%rbp), %xmm0
        vcmpltsd %xmm7, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm6, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        orl     %eax, %r8d

        vmovsd  PREVR+32(%rbp), %xmm0
        vcmpltsd %xmm7, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm6, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        orl     %eax, %r8d

        vmovsd  CURL+0(%rbp), %xmm0
        vcmpltsd %xmm7, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm6, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        orl     %eax, %r8d

        vmovsd  CURL+32(%rbp), %xmm0
        vcmpltsd %xmm7, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm6, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        orl     %eax, %r8d

        andl    $1, %r8d
        jz      .Lrie_compute

        /* zero flux */
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, FOUT+0(%rbp)
        vmovsd  %xmm0, FOUT+8(%rbp)
        vmovsd  %xmm0, FOUT+16(%rbp)
        vmovsd  %xmm0, FOUT+24(%rbp)
        vmovsd  %xmm0, FOUT+32(%rbp)
        jmp     .Lvisc

.Lrie_compute:
        /* --- compute E, U, F for L --- */
        leaq    PREVR(%rbp), %r14       /* L */
        leaq    UUL(%rbp), %r15
        leaq    FLXL(%rbp), %r12
        call_build_L:
        vmovsd  0(%r14), %xmm0          /* rho */
        vmovsd  8(%r14), %xmm1          /* u */
        vmovsd  16(%r14), %xmm2         /* v */
        vmovsd  24(%r14), %xmm3         /* w */
        vmovsd  32(%r14), %xmm4         /* p */
        vmovsd  48(%r14), %xmm5         /* re */
        /* E = 0.5*rho*(u^2+v^2+w^2) + re */
        vmulsd  %xmm1, %xmm1, %xmm6
        vmulsd  %xmm2, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vmulsd  .LC_half(%rip), %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6     /* E */
        vmovsd  %xmm6, V_EL(%rbp)
        /* U */
        vmovsd  %xmm0, 0(%r15)
        vmulsd  %xmm0, %xmm1, %xmm8
        vmovsd  %xmm8, 8(%r15)          /* rho*u */
        vmulsd  %xmm0, %xmm2, %xmm9
        vmovsd  %xmm9, 16(%r15)
        vmulsd  %xmm0, %xmm3, %xmm10
        vmovsd  %xmm10, 24(%r15)
        vmovsd  %xmm6, 32(%r15)
        /* F */
        vmovsd  %xmm8, 0(%r12)          /* rho*u */
        vmovsd  %xmm8, %xmm8, %xmm11
        vmulsd  %xmm1, %xmm11, %xmm11
        vaddsd  %xmm4, %xmm11, %xmm11
        vmovsd  %xmm11, 8(%r12)
        vmovsd  %xmm8, %xmm8, %xmm11
        vmulsd  %xmm2, %xmm11, %xmm11
        vmovsd  %xmm11, 16(%r12)
        vmovsd  %xmm8, %xmm8, %xmm11
        vmulsd  %xmm3, %xmm11, %xmm11
        vmovsd  %xmm11, 24(%r12)
        vmovsd  %xmm6, %xmm6, %xmm11
        vaddsd  %xmm4, %xmm11, %xmm11
        vmulsd  %xmm1, %xmm11, %xmm11
        vmovsd  %xmm11, 32(%r12)
        /* c_L = sqrt(gamma*p/rho) */
        vmovsd  40(%r14), %xmm12
        vmulsd  %xmm4, %xmm12, %xmm12
        vdivsd  %xmm0, %xmm12, %xmm12
        vsqrtsd %xmm12, %xmm12, %xmm12
        vmovsd  %xmm12, V_TMP2(%rbp)    /* cL */

        /* --- compute E, U, F for R --- */
        leaq    CURL(%rbp), %r14
        leaq    UUR(%rbp), %r15
        leaq    FLXR(%rbp), %r12
        vmovsd  0(%r14), %xmm0
        vmovsd  8(%r14), %xmm1
        vmovsd  16(%r14), %xmm2
        vmovsd  24(%r14), %xmm3
        vmovsd  32(%r14), %xmm4
        vmovsd  48(%r14), %xmm5
        vmulsd  %xmm1, %xmm1, %xmm6
        vmulsd  %xmm2, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vmulsd  .LC_half(%rip), %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, V_ER(%rbp)
        vmovsd  %xmm0, 0(%r15)
        vmulsd  %xmm0, %xmm1, %xmm8
        vmovsd  %xmm8, 8(%r15)
        vmulsd  %xmm0, %xmm2, %xmm9
        vmovsd  %xmm9, 16(%r15)
        vmulsd  %xmm0, %xmm3, %xmm10
        vmovsd  %xmm10, 24(%r15)
        vmovsd  %xmm6, 32(%r15)
        vmovsd  %xmm8, 0(%r12)
        vmovsd  %xmm8, %xmm8, %xmm11
        vmulsd  %xmm1, %xmm11, %xmm11
        vaddsd  %xmm4, %xmm11, %xmm11
        vmovsd  %xmm11, 8(%r12)
        vmovsd  %xmm8, %xmm8, %xmm11
        vmulsd  %xmm2, %xmm11, %xmm11
        vmovsd  %xmm11, 16(%r12)
        vmovsd  %xmm8, %xmm8, %xmm11
        vmulsd  %xmm3, %xmm11, %xmm11
        vmovsd  %xmm11, 24(%r12)
        vmovsd  %xmm6, %xmm6, %xmm11
        vaddsd  %xmm4, %xmm11, %xmm11
        vmulsd  %xmm1, %xmm11, %xmm11
        vmovsd  %xmm11, 32(%r12)
        vmovsd  40(%r14), %xmm12
        vmulsd  %xmm4, %xmm12, %xmm12
        vdivsd  %xmm0, %xmm12, %xmm12
        vsqrtsd %xmm12, %xmm12, %xmm12
        vmovsd  %xmm12, V_TMP3(%rbp)    /* cR */

        /* SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR) */
        vmovsd  PREVR+8(%rbp), %xmm0    /* uL */
        vmovsd  CURL+8(%rbp), %xmm1     /* uR */
        vmovsd  V_TMP2(%rbp), %xmm2     /* cL */
        vmovsd  V_TMP3(%rbp), %xmm3     /* cR */
        vmovsd  %xmm0, %xmm0, %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm1, %xmm1, %xmm5
        vsubsd  %xmm3, %xmm5, %xmm5
        vminsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, V_SL(%rbp)
        vmovsd  %xmm0, %xmm0, %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm1, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, V_SR(%rbp)

        /* hybrid branch test */
        movq    V_HYBRID(%rbp), %rax
        testq   %rax, %rax
        jz      .Lhllc_path
        /* shock[f-1+1] = shock[f] (cell f-1) ; shock[f+1] (cell f) */
        movq    V_SHOCK(%rbp), %rcx
        movq    V_C(%rbp), %rbx
        movq    (%rcx,%rbx,8), %rax     /* shock[c]   -> cell c-1 */
        testq   %rax, %rax
        jnz     .Lhll_path
        movq    8(%rcx,%rbx,8), %rax    /* shock[c+1] -> cell c */
        testq   %rax, %rax
        jnz     .Lhll_path
        jmp     .Lhllc_path

/* ---------------------------- HLL path -------------------------------- */
.Lhll_path:
        vmovsd  V_SL(%rbp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0
        ja      .Lcopy_FL                /* SL > 0 */
        vmovsd  V_SR(%rbp), %xmm0
        vcomisd %xmm1, %xmm0
        jb      .Lcopy_FR                /* SR < 0 */
        /* F = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL) */
        vmovsd  V_SR(%rbp), %xmm2        /* SR */
        vmovsd  V_SL(%rbp), %xmm3        /* SL */
        vmovsd  %xmm2, %xmm2, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4      /* SR*SL */
        vmovsd  %xmm2, %xmm2, %xmm5
        vsubsd  %xmm3, %xmm5, %xmm5      /* SR-SL */
        xorq    %r13, %r13
.Lhll_mix:
        movq    %r13, %rax
        shlq    $3, %rax
        leaq    FLXL(%rbp), %rcx
        vmovsd  (%rcx,%rax), %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        leaq    FLXR(%rbp), %rcx
        vmovsd  (%rcx,%rax), %xmm7
        vmulsd  %xmm3, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        leaq    UUR(%rbp), %rcx
        vmovsd  (%rcx,%rax), %xmm7
        leaq    UUL(%rbp), %rcx
        vsubsd  (%rcx,%rax), %xmm7, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vdivsd  %xmm5, %xmm6, %xmm6
        leaq    FOUT(%rbp), %rcx
        vmovsd  %xmm6, (%rcx,%rax)
        incq    %r13
        cmpq    $5, %r13
        jl      .Lhll_mix
        jmp     .Lvisc

/* --------------------------- HLLC path -------------------------------- */
.Lhllc_path:
        vmovsd  V_SL(%rbp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0
        jae     .Lcopy_FL                /* SL >= 0 */

        /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
         *      / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
        vmovsd  CURL+0(%rbp), %xmm2       /* rhoR */
        vmovsd  CURL+8(%rbp), %xmm3       /* uR */
        vmovsd  PREVR+0(%rbp), %xmm4      /* rhoL */
        vmovsd  PREVR+8(%rbp), %xmm5      /* uL */
        vmovsd  V_SR(%rbp), %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6       /* SR-uR */
        vmovsd  V_SL(%rbp), %xmm7
        vsubsd  %xmm5, %xmm7, %xmm7       /* SL-uL */

        vmovsd  %xmm2, %xmm2, %xmm8
        vmulsd  %xmm6, %xmm8, %xmm8       /* rhoR*(SR-uR) */
        vmovsd  %xmm4, %xmm4, %xmm9
        vmulsd  %xmm7, %xmm9, %xmm9       /* rhoL*(SL-uL) */

        vmovsd  %xmm8, %xmm8, %xmm10
        vmulsd  %xmm3, %xmm10, %xmm10     /* rhoR*uR*(SR-uR) */
        vmovsd  %xmm9, %xmm9, %xmm11
        vmulsd  %xmm5, %xmm11, %xmm11     /* rhoL*uL*(SL-uL) */
        vsubsd  %xmm11, %xmm10, %xmm10
        vaddsd  PREVR+32(%rbp), %xmm10, %xmm10
        vsubsd  CURL+32(%rbp), %xmm10, %xmm10
        vmovsd  %xmm8, %xmm8, %xmm12
        vsubsd  %xmm9, %xmm12, %xmm12
        vdivsd  %xmm12, %xmm10, %xmm10    /* qs */
        vmovsd  %xmm10, V_QS(%rbp)

        /* ps = rhoL*(SL-uL)*(qs-uL) + pL  = xmm9*(qs-uL)+pL */
        vmovsd  %xmm10, %xmm10, %xmm13
        vsubsd  %xmm5, %xmm13, %xmm13
        vmulsd  %xmm9, %xmm13, %xmm13
        vaddsd  PREVR+32(%rbp), %xmm13, %xmm13
        vmovsd  %xmm13, V_PS(%rbp)

        /* select state */
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm10
        jae     .Lhllc_useL
        vmovsd  V_SR(%rbp), %xmm0
        vcomisd %xmm1, %xmm0
        jae     .Lhllc_useR
        jmp     .Lcopy_FR

.Lhllc_useL:
        leaq    PREVR(%rbp), %r14
        leaq    UUL(%rbp), %r15
        leaq    FLXL(%rbp), %r12
        vmovsd  V_SL(%rbp), %xmm0
        vmovsd  %xmm0, V_TMP4(%rbp)      /* S */
        vmovsd  V_EL(%rbp), %xmm0
        vmovsd  %xmm0, V_TMP0(%rbp)      /* E_K */
        jmp     .Lhllc_star

.Lhllc_useR:
        leaq    CURL(%rbp), %r14
        leaq    UUR(%rbp), %r15
        leaq    FLXR(%rbp), %r12
        vmovsd  V_SR(%rbp), %xmm0
        vmovsd  %xmm0, V_TMP4(%rbp)
        vmovsd  V_ER(%rbp), %xmm0
        vmovsd  %xmm0, V_TMP0(%rbp)

.Lhllc_star:
        /* d = S - qs ; f = rho_K*(S-u_K)/d */
        vmovsd  V_TMP4(%rbp), %xmm0      /* S */
        vmovsd  V_QS(%rbp), %xmm1        /* qs */
        vmovsd  %xmm0, %xmm0, %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2      /* d */

        vmovsd  0(%r14), %xmm3           /* rho_K */
        vmovsd  8(%r14), %xmm4           /* u_K */
        vmovsd  %xmm0, %xmm0, %xmm5
        vsubsd  %xmm4, %xmm5, %xmm5      /* S-u_K */
        vmovsd  %xmm5, %xmm5, %xmm6
        vdivsd  %xmm2, %xmm6, %xmm6      /* (S-u_K)/d */

        vmovsd  %xmm3, %xmm3, %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7      /* Us0 = rho*(S-u)/d */
        vmovsd  %xmm7, FOUT+0(%rbp)      /* temporarily hold Us in FOUT */
        vmovsd  %xmm7, %xmm7, %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8      /* Us1 = Us0*qs */
        vmovsd  %xmm8, FOUT+8(%rbp)
        vmovsd  16(%r14), %xmm9          /* v_K */
        vmulsd  %xmm3, %xmm9, %xmm9
        vmulsd  %xmm6, %xmm9, %xmm9      /* rho*v*(S-u)/d */
        vmovsd  %xmm9, FOUT+16(%rbp)
        vmovsd  24(%r14), %xmm10
        vmulsd  %xmm3, %xmm10, %xmm10
        vmulsd  %xmm6, %xmm10, %xmm10
        vmovsd  %xmm10, FOUT+24(%rbp)
        /* Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
        vmovsd  V_TMP0(%rbp), %xmm11     /* E_K */
        vmulsd  %xmm6, %xmm11, %xmm11
        vmovsd  V_PS(%rbp), %xmm12
        vmulsd  %xmm1, %xmm12, %xmm12    /* ps*qs */
        vmovsd  32(%r14), %xmm13
        vmulsd  %xmm4, %xmm13, %xmm13    /* p_K*u_K */
        vsubsd  %xmm13, %xmm12, %xmm12
        vdivsd  %xmm2, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmovsd  %xmm11, FOUT+32(%rbp)

        /* F = F_K + S*(Us - U_K) */
        xorq    %r13, %r13
.Lhllc_fin:
        movq    %r13, %rax
        shlq    $3, %rax
        leaq    FOUT(%rbp), %rcx
        vmovsd  (%rcx,%rax), %xmm0
        vsubsd  (%r15,%rax), %xmm0, %xmm0
        vmovsd  V_TMP4(%rbp), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  (%r12,%rax), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax)
        incq    %r13
        cmpq    $5, %r13
        jl      .Lhllc_fin
        jmp     .Lvisc

.Lcopy_FL:
        vmovsd  FLXL+0(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+0(%rbp)
        vmovsd  FLXL+8(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+8(%rbp)
        vmovsd  FLXL+16(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+16(%rbp)
        vmovsd  FLXL+24(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+24(%rbp)
        vmovsd  FLXL+32(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+32(%rbp)
        jmp     .Lvisc

.Lcopy_FR:
        vmovsd  FLXR+0(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+0(%rbp)
        vmovsd  FLXR+8(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+8(%rbp)
        vmovsd  FLXR+16(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+16(%rbp)
        vmovsd  FLXR+24(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+24(%rbp)
        vmovsd  FLXR+32(%rbp), %xmm0
        vmovsd  %xmm0, FOUT+32(%rbp)

/* ---------------------- step 4: artificial viscosity ------------------- */
.Lvisc:
        movq    V_C(%rbp), %rbx          /* f = c */
        /* cell A = f-1 : q + 7*(f-1+4) = q + 7*(f+3) */
        movq    %rbx, %rax
        addq    $3, %rax
        imulq   $7, %rax, %rax
        shlq    $3, %rax
        addq    V_Q(%rbp), %rax
        movq    %rax, %r14               /* A */
        leaq    56(%r14), %r15           /* B */

        /* nu = cvisc * max(-(uB-uA), 0) */
        vmovsd  8(%r14), %xmm0            /* uA */
        vsubsd  8(%r15), %xmm0, %xmm0     /* uA - uB = -(uB-uA) */
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  V_CVISC(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, V_TMP1(%rbp)       /* nu */

        /* flux pointer: flux + 5*f */
        movq    V_FLUX(%rbp), %rdi
        movq    %rbx, %rax
        imulq   $5, %rax, %rax
        shlq    $3, %rax
        addq    %rax, %rdi

        /* CA, CB and output */
        /* component 0: rho */
        vmovsd  0(%r14), %xmm2
        vsubsd  0(%r15), %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  FOUT+0(%rbp), %xmm2, %xmm2
        vmovsd  %xmm2, 0(%rdi)

        /* components 1..3: rho*u, rho*v, rho*w */
        vmovsd  0(%r14), %xmm3            /* rhoA */
        vmovsd  0(%r15), %xmm4            /* rhoB */

        vmovsd  8(%r14), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  8(%r15), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  FOUT+8(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, 8(%rdi)

        vmovsd  16(%r14), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  16(%r15), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  FOUT+16(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, 16(%rdi)

        vmovsd  24(%r14), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  24(%r15), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  FOUT+24(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, 24(%rdi)

        /* component 4: rho*0.5*(u^2+v^2+w^2) + re */
        vmovsd  8(%r14), %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmovsd  16(%r14), %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  24(%r14), %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vmulsd  .LC_half(%rip), %xmm5, %xmm5
        vaddsd  48(%r14), %xmm5, %xmm5    /* CA4 */

        vmovsd  8(%r15), %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmovsd  16(%r15), %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmovsd  24(%r15), %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vmulsd  .LC_half(%rip), %xmm7, %xmm7
        vaddsd  48(%r15), %xmm7, %xmm7    /* CB4 */

        vsubsd  %xmm7, %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  FOUT+32(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, 32(%rdi)

.Lno_face:
        /* prevR <- curR */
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

        movq    V_C(%rbp), %rax
        incq    %rax
        movq    %rax, V_C(%rbp)
        cmpq    V_N(%rbp), %rax
        jle     .Lcell_loop

        addq    $896, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align 16
.LC_absmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align 8
.LC_one:        .double 1.0
.LC_two:        .double 2.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_half:       .double 0.5
.LC_quarter:    .double 0.25
.LC_13_12:      .double 1.0833333333333333
.LC_inv6:       .double 0.16666666666666666
.LC_p85:        .double 0.85
.LC_p75:        .double 0.75
.LC_inv010:     .double 10.0
.LC_inv050:     .double 2.0
.LC_p1:         .double 0.1
.LC_p3:         .double 0.3
.LC_p6:         .double 0.6
.LC_1em99:      .double 1e-99
.LC_1em36:      .double 1e-36
        .section .note.GNU-stack,"",@progbits
