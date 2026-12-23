/* spark_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres, double cvisc,
 *                     double *flux)
 *
 * SysV classification: integer/pointer args -> rdi, rsi, rdx, rcx, r8, r9
 *   n=rdi, q=rsi, shock=rdx, hybrid=rcx, flux=r8
 * FP args -> xmm0..xmm3: tiny, smalldens, smallpres, cvisc
 *
 * q layout: 7 doubles per cell, cell i at q + 56*i + 224
 * shock: shock[i+1] for cell i  -> shock + 8*i + 8
 * flux: 5 doubles per face, face f at flux + 40*f
 *
 * Streaming scheme:
 *   compute recon of cell -1 -> prevR
 *   for f = 0..n:  recon cell f -> curR,curL ; Riemann(prevR,curL) ; viscosity ;
 *                  prevR = curR
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---- stack offsets (from %rbp); -8..-40 are the pushed callee-saved regs ---- */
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
    .set O_CELLQ,   -552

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
    movq    %r8,  O_FLUX(%rbp)          /* flux is the 5th INTEGER-class arg */
    movsd   %xmm0, O_TINY(%rbp)
    movsd   %xmm1, O_SMLD(%rbp)
    movsd   %xmm2, O_SMLP(%rbp)
    movsd   %xmm3, O_CVISC(%rbp)

    /* ---------- compute recon for cell -1, store R into prevR ---------- */
    movq    $-1, %rbx
    call    do_cell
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
    xorq    %r12, %r12
.Lface_loop:
    movq    %r12, %rbx
    call    do_cell                  /* cell f -> curR, curL */
    call    do_riemann               /* -> flux[5f..5f+4] */
    call    do_visc                  /* += viscosity */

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
   Preserves rbx, r12.                                                   */
/* ===================================================================== */
do_cell:
    movq    O_Q(%rbp), %rax
    movq    %rbx, %rcx
    imulq   $56, %rcx, %rcx
    leaq    224(%rax,%rcx), %r13     /* &q[cell][0] */
    movq    %r13, O_CELLQ(%rbp)

    /* ---------------- flattening ---------------- */
    movq    $-56, %r14               /* j offset: -56, 0, +56 */
    movsd   .LC_one(%rip), %xmm15
    movsd   %xmm15, O_FLAT(%rbp)     /* running min, all values <= 1 */

.Lflat_loop:
    leaq    (%r13,%r14), %r15        /* &q[j][0] */
    movsd   32+56(%r15), %xmm0       /* p(j+1) */
    movsd   32-56(%r15), %xmm1       /* p(j-1) */
    subsd   %xmm1, %xmm0
    andpd   .LC_absmask(%rip), %xmm0 /* d */

    movsd   32+112(%r15), %xmm2      /* p(j+2) */
    movsd   32-112(%r15), %xmm3      /* p(j-2) */
    subsd   %xmm3, %xmm2
    andpd   .LC_absmask(%rip), %xmm2
    maxsd   .LC_1em99(%rip), %xmm2
    movsd   %xmm0, %xmm4
    divsd   %xmm2, %xmm4             /* beta */

    movsd   40(%r15), %xmm5          /* gamma(j) */
    mulsd   32(%r15), %xmm5          /* gamma*p */
    movsd   %xmm0, %xmm6
    divsd   %xmm5, %xmm6             /* z */

    movsd   8+56(%r15), %xmm7        /* u(j+1) */
    movsd   8-56(%r15), %xmm8        /* u(j-1) */
    comisd  %xmm7, %xmm8
    jbe     .Lflat_one               /* u(j-1) <= u(j+1) (or NaN) -> 1 */

    /* value = max( clamp01((0.85-beta)/(0.85-0.75)), min(1,(0.75-z)/0.5) ) */
    movsd   .LC_085(%rip), %xmm9
    subsd   %xmm4, %xmm9
    divsd   .LC_d010(%rip), %xmm9
    xorpd   %xmm10, %xmm10
    maxsd   %xmm10, %xmm9
    minsd   .LC_one(%rip), %xmm9

    movsd   .LC_075(%rip), %xmm11
    subsd   %xmm6, %xmm11
    mulsd   .LC_two(%rip), %xmm11    /* /0.5 */
    minsd   .LC_one(%rip), %xmm11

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
    xorq    %r14, %r14
.Lrec_loop:
    movq    %r14, %rcx
    shlq    $3, %rcx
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
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13_12(%rip), %xmm5
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   .LC_four(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm9
    mulsd   .LC_three(%rip), %xmm9
    addsd   %xmm9, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, O_TMP0(%rbp)      /* b1 */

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
    addsd   %xmm7, %xmm5
    movsd   %xmm5, O_TMP1(%rbp)      /* b2 */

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
    andpd   .LC_absmask(%rip), %xmm10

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
    divsd   .LC_six(%rip), %xmm5     /* p1 */
    /* p2 = (-s1 + 5 s2 + 2 s3)/6 */
    xorpd   %xmm8, %xmm8
    subsd   %xmm1, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .LC_five(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   .LC_two(%rip), %xmm9
    addsd   %xmm9, %xmm8
    divsd   .LC_six(%rip), %xmm8     /* p2 */
    /* p3 = (2 s2 + 5 s3 - s4)/6 */
    movsd   %xmm2, %xmm6
    mulsd   .LC_two(%rip), %xmm6
    movsd   %xmm3, %xmm9
    mulsd   .LC_five(%rip), %xmm9
    addsd   %xmm9, %xmm6
    subsd   %xmm4, %xmm6
    divsd   .LC_six(%rip), %xmm6     /* p3 */

    /* weights 0.1 c1, 0.6 c2, 0.3 c3 */
    movsd   %xmm13, %xmm9
    mulsd   .LC_01(%rip), %xmm9
    movsd   %xmm14, %xmm10
    mulsd   .LC_06(%rip), %xmm10
    movsd   %xmm15, %xmm11
    mulsd   .LC_03(%rip), %xmm11
    movsd   %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12
    mulsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    divsd   %xmm12, %xmm9
    movsd   %xmm9, O_TMP0(%rbp)      /* right raw */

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
    divsd   .LC_six(%rip), %xmm5     /* m1 */
    /* m2 = (2 s1 + 5 s2 - s3)/6 */
    movsd   %xmm1, %xmm8
    mulsd   .LC_two(%rip), %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .LC_five(%rip), %xmm9
    addsd   %xmm9, %xmm8
    subsd   %xmm3, %xmm8
    divsd   .LC_six(%rip), %xmm8     /* m2 */
    /* m3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd   %xmm2, %xmm6
    mulsd   .LC_eleven(%rip), %xmm6
    movsd   %xmm3, %xmm9
    mulsd   .LC_seven(%rip), %xmm9
    subsd   %xmm9, %xmm6
    movsd   %xmm4, %xmm9
    mulsd   .LC_two(%rip), %xmm9
    addsd   %xmm9, %xmm6
    divsd   .LC_six(%rip), %xmm6     /* m3 */

    /* weights 0.3 c1, 0.6 c2, 0.1 c3 */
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
    divsd   %xmm12, %xmm9
    movsd   %xmm9, O_TMP1(%rbp)      /* left raw */

    /* ---- flatten mix: val = flat*val + (1-flat)*s2 ---- */
    movsd   O_FLAT(%rbp), %xmm13
    movsd   .LC_one(%rip), %xmm14
    subsd   %xmm13, %xmm14
    movsd   O_S2(%rbp), %xmm2

    movsd   O_TMP0(%rbp), %xmm5
    mulsd   %xmm13, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm14, %xmm6
    addsd   %xmm6, %xmm5             /* right */

    movsd   O_TMP1(%rbp), %xmm7
    mulsd   %xmm13, %xmm7
    movsd   %xmm2, %xmm6
    mulsd   %xmm14, %xmm6
    addsd   %xmm6, %xmm7             /* left */

    /* ---- if (right-s2)*(s2-left) <= 0 -> both = s2 ---- */
    movsd   %xmm5, %xmm8
    subsd   %xmm2, %xmm8
    movsd   %xmm2, %xmm9
    subsd   %xmm7, %xmm9
    mulsd   %xmm9, %xmm8
    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm8
    ja      .Lrec_keep
    movsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm7
.Lrec_keep:
    movq    %r14, %rcx
    shlq    $3, %rcx
    leaq    O_CURR(%rbp), %rax
    movsd   %xmm5, (%rax,%rcx)
    leaq    O_CURL(%rbp), %rax
    movsd   %xmm7, (%rax,%rcx)

    incq    %r14
    cmpq    $7, %r14
    jl      .Lrec_loop

    /* ---- floors: density (v=0) >= smalldens, pressure (v=4) >= smallpres ---- */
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
/* do_riemann: left state O_PREVR, right state O_CURL, face index %r12.  */
/* ===================================================================== */
do_riemann:
    movq    O_FLUX(%rbp), %rax
    movq    %r12, %rcx
    imulq   $40, %rcx, %rcx
    leaq    (%rax,%rcx), %r15        /* &flux[5f] */

    /* ---- tiny check ---- */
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

    /* ---- conserved + physical fluxes + sound speeds ---- */
    leaq    O_PREVR(%rbp), %rsi
    leaq    O_CONSL(%rbp), %rdi
    leaq    O_FLUXL(%rbp), %r8
    call    build_side
    movsd   %xmm0, O_TMP0(%rbp)      /* aL */

    leaq    O_CURL(%rbp), %rsi
    leaq    O_CONSR(%rbp), %rdi
    leaq    O_FLUXR(%rbp), %r8
    call    build_side
    movsd   %xmm0, O_TMP1(%rbp)      /* aR */

    /* SL = min(uL-aL, uR-aR), SR = max(uL+aL, uR+aR) */
    leaq    O_PREVR(%rbp), %rax
    leaq    O_CURL(%rbp), %rdx
    movsd   8(%rax), %xmm1           /* uL */
    movsd   8(%rdx), %xmm2           /* uR */
    movsd   O_TMP0(%rbp), %xmm3
    movsd   O_TMP1(%rbp), %xmm4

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

    /* ---- hybrid HLL? ---- */
    movq    O_HYBRID(%rbp), %rax
    testq   %rax, %rax
    jz      .Lhllc
    movq    O_SHOCK(%rbp), %rax
    movq    %r12, %rcx
    movq    (%rax,%rcx,8), %rdx      /* shock flag of cell f-1 */
    movq    8(%rax,%rcx,8), %rsi     /* shock flag of cell f   */
    orq     %rsi, %rdx
    jz      .Lhllc

    /* ---------------- HLL ---------------- */
    movsd   O_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lcopy_fluxL             /* SL > 0 */
    movsd   O_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_fluxR             /* SR < 0 */
    movsd   O_SL(%rbp), %xmm10
    movsd   O_SR(%rbp), %xmm11
    movsd   %xmm11, %xmm12
    subsd   %xmm10, %xmm12           /* SR - SL */
    movsd   %xmm10, %xmm13
    mulsd   %xmm11, %xmm13           /* SR*SL */
    xorq    %rcx, %rcx
.Lhll_loop:
    leaq    O_FLUXL(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm0
    mulsd   %xmm11, %xmm0
    leaq    O_FLUXR(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm1
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    leaq    O_CONSR(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm2
    leaq    O_CONSL(%rbp), %rax
    subsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lhll_loop
    ret

.Lhllc:
    /* ---------------- HLLC ---------------- */
    movsd   O_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lcopy_fluxL             /* SL >= 0 */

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
    subsd   %xmm7, %xmm14
    movsd   %xmm13, %xmm0
    subsd   %xmm12, %xmm0
    divsd   %xmm0, %xmm14            /* qs */
    movsd   %xmm14, O_QS(%rbp)

    /* ps = rhoL (SL-uL)(qs-uL) + pL */
    movsd   %xmm14, %xmm1
    subsd   %xmm3, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm4, %xmm1
    movsd   %xmm1, O_PS(%rbp)

    xorpd   %xmm2, %xmm2
    movsd   O_QS(%rbp), %xmm0
    comisd  %xmm2, %xmm0
    jae     .Lstar_left              /* qs >= 0 */
    movsd   O_SR(%rbp), %xmm0
    comisd  %xmm2, %xmm0
    jb      .Lcopy_fluxR             /* SR < 0 */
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
    movsd   %xmm9, O_TMP2(%rbp)      /* S */
    movsd   O_QS(%rbp), %xmm10
    movsd   %xmm9, %xmm11
    subsd   %xmm10, %xmm11           /* S - qs */

    movsd   (%rsi), %xmm0            /* rho */
    movsd   8(%rsi), %xmm1           /* u */
    movsd   16(%rsi), %xmm2          /* v */
    movsd   24(%rsi), %xmm3          /* w */
    movsd   32(%rsi), %xmm4          /* p */

    movsd   %xmm9, %xmm5
    subsd   %xmm1, %xmm5
    divsd   %xmm11, %xmm5            /* r = (S-u)/(S-qs) */

    movsd   %xmm0, %xmm6
    mulsd   %xmm5, %xmm6             /* rho r */
    movsd   %xmm6, %xmm7
    mulsd   %xmm10, %xmm7            /* rho r qs */
    movsd   %xmm6, %xmm8
    mulsd   %xmm2, %xmm8             /* rho r v */
    movsd   %xmm6, %xmm12
    mulsd   %xmm3, %xmm12            /* rho r w */

    movsd   32(%rdi), %xmm13         /* E */
    mulsd   %xmm5, %xmm13
    movsd   O_PS(%rbp), %xmm14
    mulsd   %xmm10, %xmm14           /* ps qs */
    movsd   %xmm4, %xmm15
    mulsd   %xmm1, %xmm15            /* p u */
    subsd   %xmm15, %xmm14
    divsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13           /* star[4] */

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
/* build_side: rsi = 7-double state, rdi = cons out, r8 = phys flux out.
   Returns sound speed in xmm0.                                          */
/* ===================================================================== */
build_side:
    movsd   (%rsi), %xmm1            /* rho */
    movsd   8(%rsi), %xmm2           /* u */
    movsd   16(%rsi), %xmm3          /* v */
    movsd   24(%rsi), %xmm4          /* w */
    movsd   32(%rsi), %xmm5          /* p */
    movsd   40(%rsi), %xmm6          /* gamma */
    movsd   48(%rsi), %xmm7          /* eint/volume */

    movsd   %xmm6, %xmm0
    mulsd   %xmm5, %xmm0
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0             /* sound speed */

    movsd   %xmm2, %xmm8
    mulsd   %xmm8, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8             /* u^2+v^2+w^2 */
    movsd   .LC_half(%rip), %xmm9
    mulsd   %xmm1, %xmm9             /* 0.5 rho */
    mulsd   %xmm8, %xmm9
    addsd   %xmm7, %xmm9             /* E */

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

    movsd   %xmm10, (%r8)
    movsd   %xmm10, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm5, %xmm13
    movsd   %xmm13, 8(%r8)
    movsd   %xmm10, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm13, 16(%r8)
    movsd   %xmm10, %xmm13
    mulsd   %xmm4, %xmm13
    movsd   %xmm13, 24(%r8)
    movsd   %xmm9, %xmm13
    addsd   %xmm5, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm13, 32(%r8)
    ret

/* ===================================================================== */
/* do_visc: artificial viscosity for face %r12 from raw cells f-1 and f.  */
/* ===================================================================== */
do_visc:
    movq    O_FLUX(%rbp), %rax
    movq    %r12, %rcx
    imulq   $40, %rcx, %rcx
    leaq    (%rax,%rcx), %r15        /* &flux[5f] */

    movq    O_Q(%rbp), %rax
    movq    %r12, %rcx
    imulq   $56, %rcx, %rcx
    leaq    224(%rax,%rcx), %rdx     /* cell f   (B) */
    leaq    -56(%rdx), %rsi          /* cell f-1 (A) */

    /* nu = cvisc * max(uA - uB, 0) */
    movsd   8(%rsi), %xmm0
    subsd   8(%rdx), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   O_CVISC(%rbp), %xmm0     /* nu */

    /* mass */
    movsd   (%rsi), %xmm2
    subsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r15), %xmm2
    movsd   %xmm2, (%r15)

    /* x-momentum */
    movsd   (%rsi), %xmm2
    mulsd   8(%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   8(%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   8(%r15), %xmm2
    movsd   %xmm2, 8(%r15)

    /* y-momentum */
    movsd   (%rsi), %xmm2
    mulsd   16(%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   16(%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   16(%r15), %xmm2
    movsd   %xmm2, 16(%r15)

    /* z-momentum */
    movsd   (%rsi), %xmm2
    mulsd   24(%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   24(%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   24(%r15), %xmm2
    movsd   %xmm2, 24(%r15)

    /* energy */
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
.LC_six:        .double 6.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_quarter:    .double 0.25
.LC_13_12:      .quad   0x3FF1555555555555   /* 13.0/12.0 */
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_d010:       .quad   0x3FB9999999999998   /* 0.85 - 0.75 in double */
.LC_01:         .double 0.1
.LC_03:         .double 0.3
.LC_06:         .double 0.6
.LC_1em99:      .double 1e-99
.LC_1em36:      .double 1e-36

    .section .note.GNU-stack,"",@progbits
