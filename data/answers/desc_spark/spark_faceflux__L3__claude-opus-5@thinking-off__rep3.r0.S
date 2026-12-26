/* spark_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres, double cvisc,
 *                     double *flux)
 *
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * FP args: xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * Stack arg: flux at 8(%rsp) on entry
 *
 * q layout: 7 doubles per cell, cell i at q + 7*8*(i+4) = q + 56*i + 224
 * shock: shock[i+1] for cell i  -> shock + 8*i + 8
 * flux: 5 doubles per face, face f at flux + 40*f
 *
 * Strategy: we need, for each cell c in [-1, n], the flattening coefficient and
 * the 7-variable left/right face reconstructions.  Cell c needs q from cells
 * c-4 .. c+4 for flattening (via pressure differences of cells j-2..j+2 with
 * j = c-1..c+1) and c-2..c+2 for reconstruction.  Guard cells give us -4..n+3,
 * so c in [-1,n] uses at most cells -5..n+4 -- wait: c=-1 needs j=-2, which
 * needs cells -4..0. Fine. c=n needs j=n+1 -> cells n-1..n+3. Fine.
 *
 * We compute per-cell reconstructions into a scratch buffer of 14 doubles per
 * cell (7 right-face "R", then 7 left-face "L"), for cells -1..n, i.e. n+2
 * cells.  Then faces: face f uses R of cell f-1 and L of cell f.
 *
 * Scratch buffer allocated on the stack... but n is runtime and can be large.
 * Instead we process faces in a streaming fashion: keep the previous cell's
 * R state in a small stack area, compute current cell's (R,L), then emit face.
 *
 * Face loop f = 0..n:
 *   - need cell f-1's R  (computed in previous iteration, or at f=0 compute it)
 *   - need cell f's L
 * So: before the loop, compute cell -1's recon (R and L); store R as "prevR".
 * For f = 0..n: compute cell f's recon -> curR, curL.  Riemann(prevR, curL)
 *   -> flux[f]. Add viscosity using cells f-1 and f raw q. Then prevR = curR.
 *
 * Each recon call computes flattening coefficient for the cell too.
 *
 * Stack frame layout (relative to %rbp):
 *   -8*1  .. : saved regs via push
 *   locals:
 *     prevR: 7 doubles   -> -64(%rbp) .. -8(%rbp)   [offset -64, size 56]
 *     curR : 7 doubles   -> -128(%rbp)              [size 56]
 *     curL : 7 doubles   -> -192(%rbp)
 *     consL: 5 doubles   -> -232(%rbp)
 *     consR: 5 doubles   -> -272(%rbp)
 *     fluxL: 5 doubles   -> -312(%rbp)
 *     fluxR: 5 doubles   -> -352(%rbp)
 *     params: tiny -360, smalldens -368, smallpres -376, cvisc -384
 *     flux ptr -392, n -400, hybrid -408, shock -416, q -424
 *     scratch -432, -440, -448, -456, -464, -472, -480, -488
 *     s0..s4 for recon: -520 .. -488  (5 doubles)  -- use -560 region
 *   total: round to 640
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---- stack offsets (from %rbp) ---- */
    .set O_PREVR,   -64
    .set O_CURR,    -128
    .set O_CURL,    -192
    .set O_CONSL,   -232
    .set O_CONSR,   -272
    .set O_FLUXL,   -312
    .set O_FLUXR,   -352
    .set O_TINY,    -360
    .set O_SMLD,    -368
    .set O_SMLP,    -376
    .set O_CVISC,   -384
    .set O_FLUX,    -392
    .set O_N,       -400
    .set O_HYBRID,  -408
    .set O_SHOCK,   -416
    .set O_Q,       -424
    .set O_FLAT,    -432
    .set O_S0,      -480
    .set O_S1,      -472
    .set O_S2,      -464
    .set O_S3,      -456
    .set O_S4,      -448
    .set O_TMP0,    -488
    .set O_TMP1,    -496
    .set O_TMP2,    -504
    .set O_TMP3,    -512
    .set O_SL,      -520
    .set O_SR,      -528
    .set O_QS,      -536
    .set O_PS,      -544
    .set O_CELLQ,   -552   /* pointer to current cell's q base */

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
    movq    %rdi, O_N(%rbp)
    movq    %rsi, O_Q(%rbp)
    movq    %rdx, O_SHOCK(%rbp)
    movq    %rcx, O_HYBRID(%rbp)
    movsd   %xmm0, O_TINY(%rbp)
    movsd   %xmm1, O_SMLD(%rbp)
    movsd   %xmm2, O_SMLP(%rbp)
    movsd   %xmm3, O_CVISC(%rbp)
    /* flux pointer: 9th arg -> first stack arg.  On entry at 8(%rsp);
       after push rbp it's at 16(%rbp)... careful: entry rsp points to retaddr.
       stack arg is at 8(%rsp) on entry = 8 above retaddr.
       After push rbp: rbp = old rsp - 8; retaddr at 8(%rbp); arg at 16(%rbp). */
    movq    16(%rbp), %rax
    movq    %rax, O_FLUX(%rbp)

    /* ---------- compute recon for cell -1, store R into prevR ---------- */
    movq    $-1, %rbx            /* cell index */
    call    do_cell              /* fills O_CURR / O_CURL for cell %rbx */
    /* copy curR -> prevR */
    leaq    O_CURR(%rbp), %rsi
    leaq    O_PREVR(%rbp), %rdi
    movl    $7, %ecx
.Lcp0:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcp0

    /* ---------- face loop f = 0 .. n ---------- */
    xorq    %r12, %r12           /* r12 = f */
.Lface_loop:
    movq    %r12, %rbx
    call    do_cell              /* cell f -> curR, curL */

    /* Riemann: left state = prevR, right state = curL */
    call    do_riemann           /* writes 5 doubles to flux + 40*f */

    /* viscosity */
    call    do_visc

    /* prevR = curR */
    leaq    O_CURR(%rbp), %rsi
    leaq    O_PREVR(%rbp), %rdi
    movl    $7, %ecx
.Lcp1:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcp1

    incq    %r12
    movq    O_N(%rbp), %rax
    cmpq    %rax, %r12
    jle     .Lface_loop

    addq    $704, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ===================================================================== */
/* do_cell: cell index in %rbx.  Computes flattening coefficient and the
   7-variable right/left reconstructions into O_CURR / O_CURL.
   Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm15.
   Preserves rbx, r12, rbp.                                              */
/* ===================================================================== */
do_cell:
    /* cell base pointer: q + 56*rbx + 224 */
    movq    O_Q(%rbp), %rax
    movq    %rbx, %rcx
    imulq   $56, %rcx, %rcx
    leaq    224(%rax,%rcx), %r13
    movq    %r13, O_CELLQ(%rbp)

    /* ---------------- flattening ---------------- */
    /* loop over j = c-1, c, c+1 ; take min of three values */
    /* r14 = j offset in bytes from cell base: -56, 0, +56 */
    movq    $-56, %r14
    /* running min in O_FLAT; init to +inf-ish (use 1.0 later via min) */
    movsd   .LC_one(%rip), %xmm15
    movsd   %xmm15, O_FLAT(%rbp)     /* values are <= 1 always, so start at 1 */

.Lflat_loop:
    leaq    (%r13,%r14), %r15        /* base of cell j */
    /* pressures: p(j-2)=-112, p(j-1)=-56, p(j)=0, p(j+1)=+56, p(j+2)=+112
       pressure is var 4 -> +32 bytes */
    movsd   32+56(%r15), %xmm0       /* p(j+1) */
    movsd   32-56(%r15), %xmm1       /* p(j-1) */
    subsd   %xmm1, %xmm0
    andpd   .LC_absmask(%rip), %xmm0 /* d = |p(j+1)-p(j-1)| */
    movsd   %xmm0, O_TMP0(%rbp)      /* d */

    movsd   32+112(%r15), %xmm2      /* p(j+2) */
    movsd   32-112(%r15), %xmm3      /* p(j-2) */
    subsd   %xmm3, %xmm2
    andpd   .LC_absmask(%rip), %xmm2
    /* denom = max(|dp2|, 1e-99) */
    maxsd   .LC_1em99(%rip), %xmm2
    movsd   %xmm0, %xmm4
    divsd   %xmm2, %xmm4             /* beta */

    /* z = d / (gamma(j) * p(j)) ; gamma var 5 -> +40, p var4 -> +32 */
    movsd   40(%r15), %xmm5
    mulsd   32(%r15), %xmm5
    movsd   %xmm0, %xmm6
    divsd   %xmm5, %xmm6             /* z */

    /* compare u(j+1) < u(j-1)?  u is var1 -> +8 */
    movsd   8+56(%r15), %xmm7        /* u(j+1) */
    movsd   8-56(%r15), %xmm8        /* u(j-1) */
    comisd  %xmm7, %xmm8             /* compare xmm8 (u-) with xmm7 (u+) */
    jbe     .Lflat_one               /* if u(j-1) <= u(j+1) -> value 1
                                        (also NaN -> fall to one) */
    /* value = max( clamp01((0.85-beta)/0.10), min(1,(0.75-z)/0.50) ) */
    movsd   .LC_085(%rip), %xmm9
    subsd   %xmm4, %xmm9
    mulsd   .LC_inv010(%rip), %xmm9  /* /(0.85-0.75) */
    xorpd   %xmm10, %xmm10
    maxsd   %xmm10, %xmm9
    minsd   .LC_one(%rip), %xmm9     /* clamped 0..1 */

    movsd   .LC_075(%rip), %xmm11
    subsd   %xmm6, %xmm11
    mulsd   .LC_inv050(%rip), %xmm11 /* /(0.75-0.25) */
    minsd   .LC_one(%rip), %xmm11    /* capped at 1 */

    maxsd   %xmm11, %xmm9
    jmp     .Lflat_have
.Lflat_one:
    movsd   .LC_one(%rip), %xmm9
.Lflat_have:
    movsd   O_FLAT(%rbp), %xmm0
    minsd   %xmm9, %xmm0
    movsd   %xmm0, O_FLAT(%rbp)

    addq    $56, %r14
    cmpq    $112, %r14
    jl      .Lflat_loop

    /* ---------------- reconstruction, 7 variables ---------------- */
    xorq    %r14, %r14               /* variable index v = 0..6 */
.Lrec_loop:
    movq    %r14, %rcx
    shlq    $3, %rcx                 /* byte offset of variable */
    leaq    (%r13,%rcx), %r15        /* &q[cell][v] */

    movsd   -112(%r15), %xmm0        /* s0 */
    movsd   -56(%r15), %xmm1         /* s1 */
    movsd   (%r15), %xmm2            /* s2 */
    movsd   56(%r15), %xmm3          /* s3 */
    movsd   112(%r15), %xmm4         /* s4 */
    movsd   %xmm0, O_S0(%rbp)
    movsd   %xmm1, O_S1(%rbp)
    movsd   %xmm2, O_S2(%rbp)
    movsd   %xmm3, O_S3(%rbp)
    movsd   %xmm4, O_S4(%rbp)

    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6             /* 2 s1 */
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5             /* s0 - 2s1 + s2 */
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13_12(%rip), %xmm5
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   .LC_four(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm9
    mulsd   .LC_three(%rip), %xmm9
    addsd   %xmm9, %xmm7             /* s0 - 4s1 + 3s2 */
    mulsd   %xmm7, %xmm7
    mulsd   .LC_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm5             /* b1 */
    movsd   %xmm5, O_TMP0(%rbp)

    /* b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13_12(%rip), %xmm5
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm5             /* b2 */
    movsd   %xmm5, O_TMP1(%rbp)

    /* b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13_12(%rip), %xmm5
    movsd   %xmm2, %xmm7
    mulsd   .LC_three(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .LC_four(%rip), %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm5             /* b3 */
    movsd   %xmm5, O_TMP2(%rbp)

    /* tau = |b1 - b3| */
    movsd   O_TMP0(%rbp), %xmm10
    subsd   %xmm5, %xmm10
    andpd   .LC_absmask(%rip), %xmm10 /* tau */

    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd   .LC_one(%rip), %xmm11
    movsd   O_TMP0(%rbp), %xmm12
    addsd   .LC_1em36(%rip), %xmm12
    movsd   %xmm10, %xmm13
    divsd   %xmm12, %xmm13
    addsd   %xmm11, %xmm13           /* c1 */

    movsd   O_TMP1(%rbp), %xmm12
    addsd   .LC_1em36(%rip), %xmm12
    movsd   %xmm10, %xmm14
    divsd   %xmm12, %xmm14
    addsd   %xmm11, %xmm14           /* c2 */

    movsd   O_TMP2(%rbp), %xmm12
    addsd   .LC_1em36(%rip), %xmm12
    movsd   %xmm10, %xmm15
    divsd   %xmm12, %xmm15
    addsd   %xmm11, %xmm15           /* c3 */

    /* ---- right-face value ---- */
    /* p1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd   %xmm0, %xmm5
    mulsd   .LC_two(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .LC_seven(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm7
    mulsd   .LC_eleven(%rip), %xmm7
    addsd   %xmm7, %xmm5
    mulsd   .LC_inv6(%rip), %xmm5    /* p1 */
    /* p2 = (-s1 + 5 s2 + 2 s3)/6 */
    xorpd   %xmm8, %xmm8
    subsd   %xmm1, %xmm8             /* -s1 */
    movsd   %xmm2, %xmm9
    mulsd   .LC_five(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   .LC_two(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   .LC_inv6(%rip), %xmm8    /* p2 */
    /* p3 = (2 s2 + 5 s3 - s4)/6 */
    movsd   %xmm2, %xmm6
    mulsd   .LC_two(%rip), %xmm6
    movsd   %xmm3, %xmm9
    mulsd   .LC_five(%rip), %xmm9
    addsd   %xmm9, %xmm6
    subsd   %xmm4, %xmm6
    mulsd   .LC_inv6(%rip), %xmm6    /* p3 */

    /* weights w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
    movsd   %xmm13, %xmm9
    mulsd   .LC_01(%rip), %xmm9
    movsd   %xmm14, %xmm10
    mulsd   .LC_06(%rip), %xmm10
    movsd   %xmm15, %xmm11
    mulsd   .LC_03(%rip), %xmm11
    /* sum */
    movsd   %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12
    /* num = w1 p1 + w2 p2 + w3 p3 */
    mulsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    divsd   %xmm12, %xmm9            /* right raw */
    movsd   %xmm9, O_TMP0(%rbp)

    /* ---- left-face value ---- */
    /* m1 = (-s0 + 5 s1 + 2 s2)/6 */
    xorpd   %xmm5, %xmm5
    subsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm9
    mulsd   .LC_five(%rip), %xmm9
    addsd   %xmm9, %xmm5
    movsd   %xmm2, %xmm9
    mulsd   .LC_two(%rip), %xmm9
    addsd   %xmm9, %xmm5
    mulsd   .LC_inv6(%rip), %xmm5    /* m1 */
    /* m2 = (2 s1 + 5 s2 - s3)/6 */
    movsd   %xmm1, %xmm8
    mulsd   .LC_two(%rip), %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .LC_five(%rip), %xmm9
    addsd   %xmm9, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   .LC_inv6(%rip), %xmm8    /* m2 */
    /* m3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd   %xmm2, %xmm6
    mulsd   .LC_eleven(%rip), %xmm6
    movsd   %xmm3, %xmm9
    mulsd   .LC_seven(%rip), %xmm9
    subsd   %xmm9, %xmm6
    movsd   %xmm4, %xmm9
    mulsd   .LC_two(%rip), %xmm9
    addsd   %xmm9, %xmm6
    mulsd   .LC_inv6(%rip), %xmm6    /* m3 */

    /* weights 0.3*c1, 0.6*c2, 0.1*c3 */
    movsd   %xmm13, %xmm9
    mulsd   .LC_03(%rip), %xmm9
    movsd   %xmm14, %xmm10
    mulsd   .LC_06(%rip), %xmm10
    movsd   %xmm15, %xmm11
    mulsd   .LC_01(%rip), %xmm11
    movsd   %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12
    mulsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    divsd   %xmm12, %xmm9            /* left raw */
    movsd   %xmm9, O_TMP1(%rbp)

    /* ---- flatten mix: val = flat*val + (1-flat)*s2 ---- */
    movsd   O_FLAT(%rbp), %xmm13
    movsd   .LC_one(%rip), %xmm14
    subsd   %xmm13, %xmm14           /* 1 - flat */
    movsd   O_S2(%rbp), %xmm2

    movsd   O_TMP0(%rbp), %xmm5      /* right */
    mulsd   %xmm13, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm14, %xmm6
    addsd   %xmm6, %xmm5             /* right mixed */

    movsd   O_TMP1(%rbp), %xmm7      /* left */
    mulsd   %xmm13, %xmm7
    movsd   %xmm2, %xmm6
    mulsd   %xmm14, %xmm6
    addsd   %xmm6, %xmm7             /* left mixed */

    /* ---- monotonicity: if (right-s2)*(s2-left) <= 0 -> both = s2 ---- */
    movsd   %xmm5, %xmm8
    subsd   %xmm2, %xmm8             /* right - s2 */
    movsd   %xmm2, %xmm9
    subsd   %xmm7, %xmm9             /* s2 - left */
    mulsd   %xmm9, %xmm8
    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm8            /* compare product with 0 */
    ja      .Lrec_keep               /* product > 0 -> keep */
    movsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm7
.Lrec_keep:

    /* store */
    movq    %r14, %rcx
    shlq    $3, %rcx
    leaq    O_CURR(%rbp), %rax
    movsd   %xmm5, (%rax,%rcx)
    leaq    O_CURL(%rbp), %rax
    movsd   %xmm7, (%rax,%rcx)

    incq    %r14
    cmpq    $7, %r14
    jl      .Lrec_loop

    /* ---- floors on density (v=0) and pressure (v=4) ---- */
    movsd   O_SMLD(%rbp), %xmm0
    leaq    O_CURR(%rbp), %rax
    movsd   (%rax), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    leaq    O_CURL(%rbp), %rax
    movsd   (%rax), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    movsd   O_SMLP(%rbp), %xmm0
    leaq    O_CURR(%rbp), %rax
    movsd   32(%rax), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rax)
    leaq    O_CURL(%rbp), %rax
    movsd   32(%rax), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rax)

    ret

/* ===================================================================== */
/* do_riemann: left state in O_PREVR (cell f-1 right face),
               right state in O_CURL (cell f left face),
   face index in %r12.  Writes 5 doubles to flux + 40*f.                 */
/* ===================================================================== */
do_riemann:
    /* output pointer */
    movq    O_FLUX(%rbp), %rax
    movq    %r12, %rcx
    imulq   $40, %rcx, %rcx
    leaq    (%rax,%rcx), %r15        /* r15 = &flux[5*f] */

    /* ---- tiny check: any of rhoL,rhoR,pL,pR in (0, tiny) -> zero flux ---- */
    movsd   O_TINY(%rbp), %xmm15
    xorpd   %xmm14, %xmm14

    leaq    O_PREVR(%rbp), %rax
    leaq    O_CURL(%rbp), %rdx

    movsd   (%rax), %xmm0            /* rhoL */
    comisd  %xmm14, %xmm0
    jbe     .Lchk2
    comisd  %xmm15, %xmm0
    jb      .Lzero_flux
.Lchk2:
    movsd   (%rdx), %xmm0            /* rhoR */
    comisd  %xmm14, %xmm0
    jbe     .Lchk3
    comisd  %xmm15, %xmm0
    jb      .Lzero_flux
.Lchk3:
    movsd   32(%rax), %xmm0          /* pL */
    comisd  %xmm14, %xmm0
    jbe     .Lchk4
    comisd  %xmm15, %xmm0
    jb      .Lzero_flux
.Lchk4:
    movsd   32(%rdx), %xmm0          /* pR */
    comisd  %xmm14, %xmm0
    jbe     .Lchk_ok
    comisd  %xmm15, %xmm0
    jb      .Lzero_flux
.Lchk_ok:

    /* ---- build left conserved + physical flux + sound speed ---- */
    /* side L */
    leaq    O_PREVR(%rbp), %rsi
    leaq    O_CONSL(%rbp), %rdi
    leaq    O_FLUXL(%rbp), %r8
    call    build_side               /* returns sound speed in xmm0 */
    movsd   %xmm0, O_TMP0(%rbp)      /* aL */

    leaq    O_CURL(%rbp), %rsi
    leaq    O_CONSR(%rbp), %rdi
    leaq    O_FLUXR(%rbp), %r8
    call    build_side
    movsd   %xmm0, O_TMP1(%rbp)      /* aR */

    /* SL = min(uL - aL, uR - aR) ; SR = max(uL + aL, uR + aR) */
    leaq    O_PREVR(%rbp), %rax
    leaq    O_CURL(%rbp), %rdx
    movsd   8(%rax), %xmm1           /* uL */
    movsd   8(%rdx), %xmm2           /* uR */
    movsd   O_TMP0(%rbp), %xmm3      /* aL */
    movsd   O_TMP1(%rbp), %xmm4      /* aR */

    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm4, %xmm6
    minsd   %xmm6, %xmm5
    movsd   %xmm5, O_SL(%rbp)

    movsd   %xmm1, %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm4, %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, O_SR(%rbp)

    /* ---- decide hybrid HLL vs HLLC ---- */
    movq    O_HYBRID(%rbp), %rax
    testq   %rax, %rax
    jz      .Lhllc
    /* shock[f-1+1] = shock[f] and shock[f+1] */
    movq    O_SHOCK(%rbp), %rax
    movq    %r12, %rcx
    movq    (%rax,%rcx,8), %rdx      /* shock for cell f-1 */
    movq    8(%rax,%rcx,8), %rsi     /* shock for cell f */
    orq     %rsi, %rdx
    jz      .Lhllc
    /* ---------------- HLL branch ---------------- */
    movsd   O_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lcopy_fluxL             /* SL > 0 */
    movsd   O_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0             /* compare SR with 0 */
    jb      .Lcopy_fluxR             /* SR < 0 */
    /* HLL average */
    movsd   O_SL(%rbp), %xmm10       /* SL */
    movsd   O_SR(%rbp), %xmm11       /* SR */
    movsd   %xmm11, %xmm12
    subsd   %xmm10, %xmm12           /* SR - SL */
    movsd   %xmm10, %xmm13
    mulsd   %xmm11, %xmm13           /* SR*SL */
    xorq    %rcx, %rcx
.Lhll_loop:
    leaq    O_FLUXL(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm0
    mulsd   %xmm11, %xmm0            /* SR * FL */
    leaq    O_FLUXR(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm1
    mulsd   %xmm10, %xmm1            /* SL * FR */
    subsd   %xmm1, %xmm0
    leaq    O_CONSR(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm2
    leaq    O_CONSL(%rbp), %rax
    subsd   (%rax,%rcx,8), %xmm2     /* UR - UL */
    mulsd   %xmm13, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lhll_loop
    ret

.Lhllc:
    /* ---------------- HLLC branch ---------------- */
    movsd   O_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lcopy_fluxL             /* SL >= 0 */

    /* qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR)
            / (rhoR (SR-uR) - rhoL (SL-uL)) */
    leaq    O_PREVR(%rbp), %rax
    leaq    O_CURL(%rbp), %rdx
    movsd   (%rax), %xmm2            /* rhoL */
    movsd   8(%rax), %xmm3           /* uL */
    movsd   32(%rax), %xmm4          /* pL */
    movsd   (%rdx), %xmm5            /* rhoR */
    movsd   8(%rdx), %xmm6           /* uR */
    movsd   32(%rdx), %xmm7          /* pR */
    movsd   O_SL(%rbp), %xmm8
    movsd   O_SR(%rbp), %xmm9

    movsd   %xmm8, %xmm10
    subsd   %xmm3, %xmm10            /* SL - uL */
    movsd   %xmm9, %xmm11
    subsd   %xmm6, %xmm11            /* SR - uR */

    movsd   %xmm2, %xmm12
    mulsd   %xmm10, %xmm12           /* rhoL (SL-uL) */
    movsd   %xmm5, %xmm13
    mulsd   %xmm11, %xmm13           /* rhoR (SR-uR) */

    movsd   %xmm13, %xmm14
    mulsd   %xmm6, %xmm14            /* rhoR uR (SR-uR) */
    movsd   %xmm12, %xmm15
    mulsd   %xmm3, %xmm15            /* rhoL uL (SL-uL) */
    subsd   %xmm15, %xmm14
    addsd   %xmm4, %xmm14
    subsd   %xmm7, %xmm14            /* numerator */
    movsd   %xmm13, %xmm0
    subsd   %xmm12, %xmm0            /* denominator */
    divsd   %xmm0, %xmm14            /* qs */
    movsd   %xmm14, O_QS(%rbp)

    /* ps = rhoL (SL-uL)(qs-uL) + pL */
    movsd   %xmm14, %xmm1
    subsd   %xmm3, %xmm1             /* qs - uL */
    mulsd   %xmm12, %xmm1
    addsd   %xmm4, %xmm1
    movsd   %xmm1, O_PS(%rbp)

    /* choose side */
    xorpd   %xmm2, %xmm2
    movsd   O_QS(%rbp), %xmm0
    comisd  %xmm2, %xmm0
    jae     .Lstar_left              /* qs >= 0 -> left side with S = SL */
    movsd   O_SR(%rbp), %xmm0
    comisd  %xmm2, %xmm0
    jb      .Lcopy_fluxR             /* SR < 0 */
    /* right side with S = SR */
    leaq    O_CURL(%rbp), %rsi
    leaq    O_CONSR(%rbp), %rdi
    leaq    O_FLUXR(%rbp), %r8
    movsd   O_SR(%rbp), %xmm9
    jmp     .Lstar_common
.Lstar_left:
    leaq    O_PREVR(%rbp), %rsi
    leaq    O_CONSL(%rbp), %rdi
    leaq    O_FLUXL(%rbp), %r8
    movsd   O_SL(%rbp), %xmm9

.Lstar_common:
    /* rsi = state, rdi = cons, r8 = phys flux, xmm9 = S */
    movsd   %xmm9, O_TMP2(%rbp)      /* S */
    movsd   O_QS(%rbp), %xmm10       /* qs */
    movsd   %xmm9, %xmm11
    subsd   %xmm10, %xmm11           /* S - qs */
    movsd   %xmm11, O_TMP3(%rbp)

    movsd   (%rsi), %xmm0            /* rho */
    movsd   8(%rsi), %xmm1           /* u */
    movsd   16(%rsi), %xmm2          /* v */
    movsd   24(%rsi), %xmm3          /* w */
    movsd   32(%rsi), %xmm4          /* p */

    movsd   %xmm9, %xmm5
    subsd   %xmm1, %xmm5             /* S - u */
    divsd   %xmm11, %xmm5            /* r = (S-u)/(S-qs) */

    /* star[0] = rho*r */
    movsd   %xmm0, %xmm6
    mulsd   %xmm5, %xmm6             /* rho r */
    /* star[1] = rho r qs */
    movsd   %xmm6, %xmm7
    mulsd   %xmm10, %xmm7
    /* star[2] = rho v r ; star[3] = rho w r */
    movsd   %xmm6, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm6, %xmm12
    mulsd   %xmm3, %xmm12
    /* star[4] = E r + (ps qs - p u)/(S - qs) */
    movsd   32(%rdi), %xmm13         /* E = cons[4] */
    mulsd   %xmm5, %xmm13
    movsd   O_PS(%rbp), %xmm14
    mulsd   %xmm10, %xmm14           /* ps qs */
    movsd   %xmm4, %xmm15
    mulsd   %xmm1, %xmm15            /* p u */
    subsd   %xmm15, %xmm14
    divsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13           /* star[4] */

    /* flux = phys + S*(star - cons) */
    movsd   O_TMP2(%rbp), %xmm9      /* S */

    movsd   %xmm6, %xmm0
    subsd   (%rdi), %xmm0
    mulsd   %xmm9, %xmm0
    addsd   (%r8), %xmm0
    movsd   %xmm0, (%r15)

    movsd   %xmm7, %xmm0
    subsd   8(%rdi), %xmm0
    mulsd   %xmm9, %xmm0
    addsd   8(%r8), %xmm0
    movsd   %xmm0, 8(%r15)

    movsd   %xmm8, %xmm0
    subsd   16(%rdi), %xmm0
    mulsd   %xmm9, %xmm0
    addsd   16(%r8), %xmm0
    movsd   %xmm0, 16(%r15)

    movsd   %xmm12, %xmm0
    subsd   24(%rdi), %xmm0
    mulsd   %xmm9, %xmm0
    addsd   24(%r8), %xmm0
    movsd   %xmm0, 24(%r15)

    movsd   %xmm13, %xmm0
    subsd   32(%rdi), %xmm0
    mulsd   %xmm9, %xmm0
    addsd   32(%r8), %xmm0
    movsd   %xmm0, 32(%r15)
    ret

.Lcopy_fluxL:
    leaq    O_FLUXL(%rbp), %rax
    jmp     .Lcopy5
.Lcopy_fluxR:
    leaq    O_FLUXR(%rbp), %rax
.Lcopy5:
    movsd   (%rax), %xmm0
    movsd   %xmm0, (%r15)
    movsd   8(%rax), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   16(%rax), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   24(%rax), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   32(%rax), %xmm0
    movsd   %xmm0, 32(%r15)
    ret

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    ret

/* ===================================================================== */
/* build_side: rsi = 7-double state, rdi = cons out (5), r8 = flux out (5)
   returns sound speed in xmm0.  Clobbers xmm1-xmm8, rax.                */
/* ===================================================================== */
build_side:
    movsd   (%rsi), %xmm1            /* rho */
    movsd   8(%rsi), %xmm2           /* u */
    movsd   16(%rsi), %xmm3          /* v */
    movsd   24(%rsi), %xmm4          /* w */
    movsd   32(%rsi), %xmm5          /* p */
    movsd   40(%rsi), %xmm6          /* gamma */
    movsd   48(%rsi), %xmm7          /* eint per volume */

    /* sound speed = sqrt(gamma p / rho) */
    movsd   %xmm6, %xmm0
    mulsd   %xmm5, %xmm0
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0

    /* ke = 0.5 rho (u^2+v^2+w^2) */
    movsd   %xmm2, %xmm8
    mulsd   %xmm8, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8             /* u^2+v^2+w^2 */
    movsd   %xmm8, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   .LC_half(%rip), %xmm9
    addsd   %xmm7, %xmm9             /* E */

    /* cons */
    movsd   %xmm1, (%rdi)
    movsd   %xmm1, %xmm10
    mulsd   %xmm2, %xmm10            /* rho u */
    movsd   %xmm10, 8(%rdi)
    movsd   %xmm1, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   %xmm11, 16(%rdi)
    movsd   %xmm1, %xmm12
    mulsd   %xmm4, %xmm12
    movsd   %xmm12, 24(%rdi)
    movsd   %xmm9, 32(%rdi)

    /* phys flux */
    movsd   %xmm10, (%r8)            /* rho u */
    movsd   %xmm10, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm5, %xmm13            /* rho u u + p */
    movsd   %xmm13, 8(%r8)
    movsd   %xmm10, %xmm13
    mulsd   %xmm3, %xmm13            /* rho u v */
    movsd   %xmm13, 16(%r8)
    movsd   %xmm10, %xmm13
    mulsd   %xmm4, %xmm13            /* rho u w */
    movsd   %xmm13, 24(%r8)
    movsd   %xmm9, %xmm13
    addsd   %xmm5, %xmm13
    mulsd   %xmm2, %xmm13            /* (E+p) u */
    movsd   %xmm13, 32(%r8)
    ret

/* ===================================================================== */
/* do_visc: adds artificial viscosity for face %r12 using raw cell values
   of cells f-1 and f.                                                   */
/* ===================================================================== */
do_visc:
    movq    O_FLUX(%rbp), %rax
    movq    %r12, %rcx
    imulq   $40, %rcx, %rcx
    leaq    (%rax,%rcx), %r15        /* &flux[5f] */

    /* cell f-1 base: q + 56*(f-1) + 224 ; cell f base: +56 */
    movq    O_Q(%rbp), %rax
    movq    %r12, %rcx
    imulq   $56, %rcx, %rcx
    leaq    224(%rax,%rcx), %rdx     /* cell f */
    leaq    -56(%rdx), %rsi          /* cell f-1 = A */

    /* nu = cvisc * max(uA - uB, 0) */
    movsd   8(%rsi), %xmm0
    subsd   8(%rdx), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   O_CVISC(%rbp), %xmm0
    movsd   %xmm0, O_TMP0(%rbp)      /* nu */

    /* conserved(A) into TMP area via inline computation, subtract conserved(B) */
    /* component 0: rho */
    movsd   (%rsi), %xmm2
    subsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r15), %xmm2
    movsd   %xmm2, (%r15)

    /* component 1: rho u */
    movsd   (%rsi), %xmm2
    mulsd   8(%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   8(%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   8(%r15), %xmm2
    movsd   %xmm2, 8(%r15)

    /* component 2: rho v */
    movsd   (%rsi), %xmm2
    mulsd   16(%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   16(%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   16(%r15), %xmm2
    movsd   %xmm2, 16(%r15)

    /* component 3: rho w */
    movsd   (%rsi), %xmm2
    mulsd   24(%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   24(%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   24(%r15), %xmm2
    movsd   %xmm2, 24(%r15)

    /* component 4: rho*(u^2+v^2+w^2)/2 + eint */
    /* A */
    movsd   8(%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    movsd   16(%rsi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   24(%rsi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   (%rsi), %xmm4
    mulsd   .LC_half(%rip), %xmm4
    addsd   48(%rsi), %xmm4
    /* B */
    movsd   8(%rdx), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   16(%rdx), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm6
    movsd   24(%rdx), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm6
    mulsd   (%rdx), %xmm6
    mulsd   .LC_half(%rip), %xmm6
    addsd   48(%rdx), %xmm6

    subsd   %xmm6, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   32(%r15), %xmm4
    movsd   %xmm4, 32(%r15)
    ret

    .size spark_faceflux, .-spark_faceflux

/* ===================================================================== */
    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:        .double 1.0
.LC_half:       .double 0.5
.LC_two:        .double 2.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_quarter:    .double 0.25
.LC_inv6:       .double 0.16666666666666666
.LC_13_12:      .double 1.0833333333333333
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_inv010:     .double 10.0
.LC_inv050:     .double 2.0
.LC_01:         .double 0.1
.LC_03:         .double 0.3
.LC_06:         .double 0.6
.LC_1em99:      .double 1e-99
.LC_1em36:      .double 1e-36

    .section .note.GNU-stack,"",@progbits
