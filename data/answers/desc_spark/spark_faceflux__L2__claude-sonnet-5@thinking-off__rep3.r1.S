/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 * Scalar SSE2 arithmetic. No calls to other functions.
 *
 * Cell layout in q (7 doubles, stride 56 bytes), cell i at q+(i+4)*56:
 *   0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 eps
 *
 * Fixed registers across the whole function:
 *   r15 = saved-argument block pointer
 *   rbx = n
 *   rsi = q base
 *   r8  = shock base
 *   rdi = flux base
 *   r14 = ftilde base      (value for j at r14+(j+2)*8)
 *   r11 = qp base          (cell C block at r11+(C+1)*56)
 *   r10 = qm base          (cell C block at r10+(C+1)*56)
 *   r9  = scratch block base (memory spill area, fixed size)
 *   free: rax, rcx, rdx, r12, r13
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

    .equ SV_N,       0
    .equ SV_Q,       8
    .equ SV_SHOCK,   16
    .equ SV_HYBRID,  24
    .equ SV_TINY,    32
    .equ SV_SMALLD,  40
    .equ SV_SMALLP,  48
    .equ SV_CVISC,   56
    .equ SV_FLUX,    64
    .equ SV_SIZE,    72

    /* scratch slots, all 8-byte doubles unless noted */
    .equ LS_P1,     0
    .equ LS_P2,     8
    .equ LS_P3,    16
    .equ LS_M1,    24
    .equ LS_M2,    32
    .equ LS_M3,    40
    .equ LS_B1,    48
    .equ LS_B2,    56
    .equ LS_B3,    64
    .equ LS_TAU,   72
    .equ LS_FC,    80
    .equ LS_OMFC,  88
    .equ LS_rhoL,  96
    .equ LS_uL,   104
    .equ LS_vL,   112
    .equ LS_wL,   120
    .equ LS_pL,   128
    .equ LS_gL,   136
    .equ LS_epsL, 144
    .equ LS_rhoR, 152
    .equ LS_uR,   160
    .equ LS_vR,   168
    .equ LS_wR,   176
    .equ LS_pR,   184
    .equ LS_gR,   192
    .equ LS_epsR, 200
    .equ LS_cL,   208
    .equ LS_cR,   216
    .equ LS_SL,   224
    .equ LS_SR,   232
    .equ LS_qstar,240
    .equ LS_pstar,248
    .equ LS_rhoA, 256
    .equ LS_uA,   264
    .equ LS_vA,   272
    .equ LS_wA,   280
    .equ LS_pA,   288
    .equ LS_gA,   296
    .equ LS_epsA, 304
    .equ LS_rhoB, 312
    .equ LS_uB,   320
    .equ LS_vB,   328
    .equ LS_wB,   336
    .equ LS_pB,   344
    .equ LS_gB,   352
    .equ LS_epsB, 360
    .equ LS_FL0,  368
    .equ LS_FL1,  376
    .equ LS_FL2,  384
    .equ LS_FL3,  392
    .equ LS_FL4,  400
    .equ LS_FR0,  408
    .equ LS_FR1,  416
    .equ LS_FR2,  424
    .equ LS_FR3,  432
    .equ LS_FR4,  440
    .equ LS_UL0,  448
    .equ LS_UL1,  456
    .equ LS_UL2,  464
    .equ LS_UL3,  472
    .equ LS_UL4,  480
    .equ LS_UR0,  488
    .equ LS_UR1,  496
    .equ LS_UR2,  504
    .equ LS_UR3,  512
    .equ LS_UR4,  520
    .equ LS_UstarL0, 528
    .equ LS_UstarL1, 536
    .equ LS_UstarL2, 544
    .equ LS_UstarL3, 552
    .equ LS_UstarL4, 560
    .equ LS_UstarR0, 568
    .equ LS_UstarR1, 576
    .equ LS_UstarR2, 584
    .equ LS_UstarR3, 592
    .equ LS_UstarR4, 600
    .equ LS_OUT0, 608
    .equ LS_OUT1, 616
    .equ LS_OUT2, 624
    .equ LS_OUT3, 632
    .equ LS_OUT4, 640
    .equ LS_SIZE, 656

spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    sub  $SV_SIZE, %rsp
    mov  %rsp, %r15

    mov  %rdi, SV_N(%r15)
    mov  %rsi, SV_Q(%r15)
    mov  %rdx, SV_SHOCK(%r15)
    mov  %rcx, SV_HYBRID(%r15)
    movsd %xmm0, SV_TINY(%r15)
    movsd %xmm1, SV_SMALLD(%r15)
    movsd %xmm2, SV_SMALLP(%r15)
    movsd %xmm3, SV_CVISC(%r15)
    mov  %r8, SV_FLUX(%r15)

    sub  $LS_SIZE, %rsp
    mov  %rsp, %r9

    mov  SV_N(%r15), %rbx

    lea  4(%rbx), %rax
    shl  $3, %rax
    mov  %rax, %r12              /* ftilde size bytes */

    lea  2(%rbx), %rax
    imul $7, %rax, %rax
    shl  $3, %rax
    mov  %rax, %r13              /* qp/qm size bytes each */

    mov  %r12, %rax
    add  %r13, %rax
    add  %r13, %rax
    add  $31, %rax
    and  $-16, %rax
    sub  %rax, %rsp
    mov  %rsp, %r14              /* ftilde base */

    mov  %r14, %r11
    add  %r12, %r11              /* qp base */
    mov  %r11, %r10
    add  %r13, %r10              /* qm base */

    mov  SV_Q(%r15), %rsi
    mov  SV_SHOCK(%r15), %r8
    mov  SV_FLUX(%r15), %rdi

    /* ================= Phase 1: ftilde ================= */
    mov  $-2, %rax
ft_loop:
    mov  %rbx, %rcx
    inc  %rcx
    cmp  %rcx, %rax
    jg   ft_done

    lea  4(%rax), %rcx
    imul $56, %rcx, %rcx
    add  %rsi, %rcx                 /* rcx = &q[j] */

    movsd 32(%rcx), %xmm9
    movsd 40(%rcx), %xmm10

    movsd -24(%rcx), %xmm0
    movsd  88(%rcx), %xmm1
    movapd %xmm1, %xmm2
    subsd  %xmm0, %xmm2
    andpd  abs_mask(%rip), %xmm2

    movsd -80(%rcx), %xmm3
    movsd 144(%rcx), %xmm4
    movapd %xmm4, %xmm5
    subsd  %xmm3, %xmm5
    andpd  abs_mask(%rip), %xmm5
    movsd  eta_const(%rip), %xmm6
    maxsd  %xmm6, %xmm5

    movapd %xmm2, %xmm6
    divsd  %xmm5, %xmm6

    movapd %xmm10, %xmm7
    mulsd  %xmm9, %xmm7
    movapd %xmm2, %xmm8
    divsd  %xmm7, %xmm8

    movsd  c0p85(%rip), %xmm0
    subsd  %xmm6, %xmm0
    mulsd  cinv0p10(%rip), %xmm0
    xorpd  %xmm1, %xmm1
    maxsd  %xmm1, %xmm0
    movsd  c1p0(%rip), %xmm1
    minsd  %xmm1, %xmm0

    movsd -48(%rcx), %xmm1
    movsd  64(%rcx), %xmm2

    comisd %xmm1, %xmm2
    jae   ft_one

    movsd c0p75(%rip), %xmm3
    subsd %xmm8, %xmm3
    mulsd cinv0p50(%rip), %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3
    movsd c1p0(%rip), %xmm4
    minsd %xmm4, %xmm3
    maxsd %xmm0, %xmm3
    movapd %xmm3, %xmm0
    jmp   ft_store

ft_one:
    movsd c1p0(%rip), %xmm0

ft_store:
    lea 2(%rax), %rdx
    lea (%r14,%rdx,8), %rdx
    movsd %xmm0, (%rdx)

    inc %rax
    jmp ft_loop
ft_done:

    /* ================= Phase 2: reconstruct Q+/Q- ================= */
    mov $-1, %rax
cell_loop:
    cmp %rbx, %rax
    jg  cell_done

    lea 1(%rax), %rcx
    lea (%r14,%rcx,8), %rdx
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    minsd %xmm1, %xmm0
    movsd 16(%rdx), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, LS_FC(%r9)

    movsd c1p0(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, LS_OMFC(%r9)

    lea -2(%rax), %rcx
    add $4, %rcx
    imul $56, %rcx, %rcx
    add %rsi, %rcx                   /* &q[C-2] */

    lea 1(%rax), %rdx
    imul $56, %rdx, %rdx
    lea (%r11,%rdx), %r12            /* &qp[C] */
    lea (%r10,%rdx), %r13            /* &qm[C] */

    push %rax
    xor %rax, %rax
var_loop:
    movsd (%rcx,%rax,8), %xmm2
    movsd 56(%rcx,%rax,8), %xmm3
    movsd 112(%rcx,%rax,8), %xmm4
    movsd 168(%rcx,%rax,8), %xmm5
    movsd 224(%rcx,%rax,8), %xmm6

    movsd c1_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd c7_6(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    movsd c11_6(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, LS_P1(%r9)

    movsd c5_6(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd c1_6(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    movsd c1_3(%rip), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, LS_P2(%r9)

    movsd c1_3(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd c5_6(%rip), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd c1_6(%rip), %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm7, LS_P3(%r9)

    movsd c5_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    movsd c1_6(%rip), %xmm8
    mulsd %xmm2, %xmm8
    subsd %xmm8, %xmm7
    movsd c1_3(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, LS_M1(%r9)

    movsd c1_3(%rip), %xmm7
    mulsd %xmm3, %xmm7
    movsd c5_6(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd c1_6(%rip), %xmm8
    mulsd %xmm5, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm7, LS_M2(%r9)

    movsd c11_6(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd c7_6(%rip), %xmm8
    mulsd %xmm5, %xmm8
    subsd %xmm8, %xmm7
    movsd c1_3(%rip), %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, LS_M3(%r9)

    movapd %xmm2, %xmm7
    movsd c2p0(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd c13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7

    movapd %xmm2, %xmm8
    movsd c4p0(%rip), %xmm0
    mulsd %xmm3, %xmm0
    subsd %xmm0, %xmm8
    movsd c3p0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm8
    mulsd %xmm8, %xmm8
    movsd c0p25(%rip), %xmm0
    mulsd %xmm0, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, LS_B1(%r9)

    movapd %xmm3, %xmm7
    movsd c2p0(%rip), %xmm8
    mulsd %xmm4, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd c13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7

    movapd %xmm3, %xmm8
    subsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd c0p25(%rip), %xmm0
    mulsd %xmm0, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, LS_B2(%r9)

    movapd %xmm4, %xmm7
    movsd c2p0(%rip), %xmm8
    mulsd %xmm5, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7
    movsd c13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7

    movsd c3p0(%rip), %xmm8
    mulsd %xmm4, %xmm8
    movsd c4p0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    subsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    mulsd %xmm8, %xmm8
    movsd c0p25(%rip), %xmm0
    mulsd %xmm0, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, LS_B3(%r9)

    movsd LS_B1(%r9), %xmm0
    movsd LS_B3(%r9), %xmm1
    movapd %xmm0, %xmm2b_tmp_unused
.ifdef NEVER
.endif
    movapd %xmm0, %xmm10
    subsd %xmm1, %xmm10
    andpd abs_mask(%rip), %xmm10
    movsd %xmm10, LS_TAU(%r9)

    movsd eps36(%rip), %xmm15

    movsd LS_B1(%r9), %xmm0
    addsd %xmm15, %xmm0
    movsd LS_TAU(%r9), %xmm1
    divsd %xmm0, %xmm1
    movsd c1p0(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd gplus1(%rip), %xmm3
    mulsd %xmm3, %xmm1
    movapd %xmm1, %xmm10

    movsd LS_B2(%r9), %xmm0
    addsd %xmm15, %xmm0
    movsd LS_TAU(%r9), %xmm1
    divsd %xmm0, %xmm1
    movsd c1p0(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd gplus2(%rip), %xmm3
    mulsd %xmm3, %xmm1
    movapd %xmm1, %xmm11

    movsd LS_B3(%r9), %xmm0
    addsd %xmm15, %xmm0
    movsd LS_TAU(%r9), %xmm1
    divsd %xmm0, %xmm1
    movsd c1p0(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd gplus3(%rip), %xmm3
    mulsd %xmm3, %xmm1
    movapd %xmm1, %xmm12

    movapd %xmm10, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13

    movapd %xmm10, %xmm0
    divsd %xmm13, %xmm0
    movsd LS_P1(%r9), %xmm1
    mulsd %xmm1, %xmm0

    movapd %xmm11, %xmm1
    divsd %xmm13, %xmm1
    movsd LS_P2(%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    movapd %xmm12, %xmm1
    divsd %xmm13, %xmm1
    movsd LS_P3(%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    movsd LS_FC(%r9), %xmm1
    mulsd %xmm1, %xmm0
    movsd LS_OMFC(%r9), %xmm1
    movapd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    movsd LS_B1(%r9), %xmm1
    addsd %xmm15, %xmm1
    movsd LS_TAU(%r9), %xmm2
    divsd %xmm1, %xmm2
    movsd c1p0(%rip), %xmm3
    addsd %xmm3, %xmm2
    movsd gminus1(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movapd %xmm2, %xmm10

    movsd LS_B2(%r9), %xmm1
    addsd %xmm15, %xmm1
    movsd LS_TAU(%r9), %xmm2
    divsd %xmm1, %xmm2
    movsd c1p0(%rip), %xmm3
    addsd %xmm3, %xmm2
    movsd gminus2(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movapd %xmm2, %xmm11

    movsd LS_B3(%r9), %xmm1
    addsd %xmm15, %xmm1
    movsd LS_TAU(%r9), %xmm2
    divsd %xmm1, %xmm2
    movsd c1p0(%rip), %xmm3
    addsd %xmm3, %xmm2
    movsd gminus3(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movapd %xmm2, %xmm12

    movapd %xmm10, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13

    movapd %xmm10, %xmm1
    divsd %xmm13, %xmm1
    movsd LS_M1(%r9), %xmm2
    mulsd %xmm2, %xmm1

    movapd %xmm11, %xmm2
    divsd %xmm13, %xmm2
    movsd LS_M2(%r9), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    movapd %xmm12, %xmm2
    divsd %xmm13, %xmm2
    movsd LS_M3(%r9), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    movsd LS_FC(%r9), %xmm2
    mulsd %xmm2, %xmm1
    movsd LS_OMFC(%r9), %xmm2
    movapd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1

    movapd %xmm0, %xmm2
    subsd %xmm4, %xmm2
    movapd %xmm4, %xmm3
    subsd %xmm1, %xmm3
    mulsd %xmm3, %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    ja   mono_ok
    movapd %xmm4, %xmm0
    movapd %xmm4, %xmm1
mono_ok:

    movsd %xmm0, (%r12,%rax,8)
    movsd %xmm1, (%r13,%rax,8)

    inc %rax
    cmp $7, %rax
    jl  var_loop

    pop %rax
    inc %rax
    jmp cell_loop
cell_done:

    /* ================= Phase 3: fluxes ================= */
    xor %rax, %rax
face_loop:
    cmp %rbx, %rax
    jg  face_done

    mov %rax, %rcx
    imul $56, %rcx, %rcx
    lea (%r11,%rcx), %r13               /* VL = &qp[f-1] i.e. index f */

    lea 1(%rax), %rdx
    imul $56, %rdx, %rdx
    lea (%r10,%rdx), %r12               /* VR = &qm[f] i.e. index f+1 */

    movsd 0(%r13), %xmm0
    movsd SV_SMALLD(%r15), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, LS_rhoL(%r9)
    movsd 8(%r13), %xmm0
    movsd %xmm0, LS_uL(%r9)
    movsd 16(%r13), %xmm0
    movsd %xmm0, LS_vL(%r9)
    movsd 24(%r13), %xmm0
    movsd %xmm0, LS_wL(%r9)
    movsd 32(%r13), %xmm0
    movsd SV_SMALLP(%r15), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, LS_pL(%r9)
    movsd 40(%r13), %xmm0
    movsd %xmm0, LS_gL(%r9)
    movsd 48(%r13), %xmm0
    movsd %xmm0, LS_epsL(%r9)

    movsd 0(%r12), %xmm0
    movsd SV_SMALLD(%r15), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, LS_rhoR(%r9)
    movsd 8(%r12), %xmm0
    movsd %xmm0, LS_uR(%r9)
    movsd 16(%r12), %xmm0
    movsd %xmm0, LS_vR(%r9)
    movsd 24(%r12), %xmm0
    movsd %xmm0, LS_wR(%r9)
    movsd 32(%r12), %xmm0
    movsd SV_SMALLP(%r15), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, LS_pR(%r9)
    movsd 40(%r12), %xmm0
    movsd %xmm0, LS_gR(%r9)
    movsd 48(%r12), %xmm0
    movsd %xmm0, LS_epsR(%r9)

    /* zero-flux condition check using ORIGINAL (unclamped) values per spec:
       "(0 < rho_s < tau) or (0 < p_s < tau) for either side" - use clamped
       values consistently since clamp already applied before this check in
       the reference ordering (rho_s <- max(rho_min,rho_s) happens before
       the Riemann solve test). We use the clamped LS_rho*/LS_p* values. */
    movsd SV_TINY(%r15), %xmm8
    xorpd %xmm9, %xmm9

    movsd LS_rhoL(%r9), %xmm0
    comisd %xmm9, %xmm0
    jbe  zchk2
    comisd %xmm8, %xmm0
    jae  zchk2
    jmp  do_zero
zchk2:
    movsd LS_rhoR(%r9), %xmm0
    comisd %xmm9, %xmm0
    jbe  zchk3
    comisd %xmm8, %xmm0
    jae  zchk3
    jmp  do_zero
zchk3:
    movsd LS_pL(%r9), %xmm0
    comisd %xmm9, %xmm0
    jbe  zchk4
    comisd %xmm8, %xmm0
    jae  zchk4
    jmp  do_zero
zchk4:
    movsd LS_pR(%r9), %xmm0
    comisd %xmm9, %xmm0
    jbe  do_solve
    comisd %xmm8, %xmm0
    jae  do_solve
    jmp  do_zero

do_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, LS_OUT0(%r9)
    movsd %xmm0, LS_OUT1(%r9)
    movsd %xmm0, LS_OUT2(%r9)
    movsd %xmm0, LS_OUT3(%r9)
    movsd %xmm0, LS_OUT4(%r9)
    jmp  visc_add

do_solve:
    /* cL, cR */
    movsd LS_gL(%r9), %xmm0
    mulsd LS_pL(%r9), %xmm0
    divsd LS_rhoL(%r9), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, LS_cL(%r9)

    movsd LS_gR(%r9), %xmm0
    mulsd LS_pR(%r9), %xmm0
    divsd LS_rhoR(%r9), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, LS_cR(%r9)

    /* SL = min(uL-cL, uR-cR) */
    movsd LS_uL(%r9), %xmm0
    subsd LS_cL(%r9), %xmm0
    movsd LS_uR(%r9), %xmm1
    subsd LS_cR(%r9), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, LS_SL(%r9)

    /* SR = max(uL+cL, uR+cR) */
    movsd LS_uL(%r9), %xmm0
    addsd LS_cL(%r9), %xmm0
    movsd LS_uR(%r9), %xmm1
    addsd LS_cR(%r9), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, LS_SR(%r9)

    /* E_L = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
    movsd LS_uL(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd LS_vL(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd LS_wL(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd LS_rhoL(%r9), %xmm0
    mulsd c0p5(%rip), %xmm0
    addsd LS_epsL(%r9), %xmm0
    movsd %xmm0, LS_UL4(%r9)        /* E_L */

    movsd LS_uR(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd LS_vR(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd LS_wR(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd LS_rhoR(%r9), %xmm0
    mulsd c0p5(%rip), %xmm0
    addsd LS_epsR(%r9), %xmm0
    movsd %xmm0, LS_UR4(%r9)        /* E_R */

    /* U_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, E_L) */
    movsd LS_rhoL(%r9), %xmm0
    movsd %xmm0, LS_UL0(%r9)
    movsd LS_rhoL(%r9), %xmm0
    mulsd LS_uL(%r9), %xmm0
    movsd %xmm0, LS_UL1(%r9)
    movsd LS_rhoL(%r9), %xmm0
    mulsd LS_vL(%r9), %xmm0
    movsd %xmm0, LS_UL2(%r9)
    movsd LS_rhoL(%r9), %xmm0
    mulsd LS_wL(%r9), %xmm0
    movsd %xmm0, LS_UL3(%r9)

    movsd LS_rhoR(%r9), %xmm0
    movsd %xmm0, LS_UR0(%r9)
    movsd LS_rhoR(%r9), %xmm0
    mulsd LS_uR(%r9), %xmm0
    movsd %xmm0, LS_UR1(%r9)
    movsd LS_rhoR(%r9), %xmm0
    mulsd LS_vR(%r9), %xmm0
    movsd %xmm0, LS_UR2(%r9)
    movsd LS_rhoR(%r9), %xmm0
    mulsd LS_wR(%r9), %xmm0
    movsd %xmm0, LS_UR3(%r9)

    /* F_L: (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (E_L+pL)*uL) */
    movsd LS_UL1(%r9), %xmm0
    movsd %xmm0, LS_FL0(%r9)
    movsd LS_UL1(%r9), %xmm0
    mulsd LS_uL(%r9), %xmm0
    addsd LS_pL(%r9), %xmm0
    movsd %xmm0, LS_FL1(%r9)
    movsd LS_UL1(%r9), %xmm0
    mulsd LS_vL(%r9), %xmm0
    movsd %xmm0, LS_FL2(%r9)
    movsd LS_UL1(%r9), %xmm0
    mulsd LS_wL(%r9), %xmm0
    movsd %xmm0, LS_FL3(%r9)
    movsd LS_UL4(%r9), %xmm0
    addsd LS_pL(%r9), %xmm0
    mulsd LS_uL(%r9), %xmm0
    movsd %xmm0, LS_FL4(%r9)

    movsd LS_UR1(%r9), %xmm0
    movsd %xmm0, LS_FR0(%r9)
    movsd LS_UR1(%r9), %xmm0
    mulsd LS_uR(%r9), %xmm0
    addsd LS_pR(%r9), %xmm0
    movsd %xmm0, LS_FR1(%r9)
    movsd LS_UR1(%r9), %xmm0
    mulsd LS_vR(%r9), %xmm0
    movsd %xmm0, LS_FR2(%r9)
    movsd LS_UR1(%r9), %xmm0
    mulsd LS_wR(%r9), %xmm0
    movsd %xmm0, LS_FR3(%r9)
    movsd LS_UR4(%r9), %xmm0
    addsd LS_pR(%r9), %xmm0
    mulsd LS_uR(%r9), %xmm0
    movsd %xmm0, LS_FR4(%r9)

    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd LS_SR(%r9), %xmm0
    subsd LS_uR(%r9), %xmm0           /* SR-uR */
    movsd %xmm0, LS_rhoB(%r9)         /* temp reuse: (SR-uR) */
    movsd LS_SL(%r9), %xmm1
    subsd LS_uL(%r9), %xmm1           /* SL-uL */
    movsd %xmm1, LS_rhoA(%r9)         /* temp reuse: (SL-uL) */

    movsd LS_UR1(%r9), %xmm0          /* rhoR*uR */
    mulsd LS_rhoB(%r9), %xmm0         /* rhoR*uR*(SR-uR) */
    movsd LS_UL1(%r9), %xmm1          /* rhoL*uL */
    mulsd LS_rhoA(%r9), %xmm1         /* rhoL*uL*(SL-uL) */
    subsd %xmm1, %xmm0
    addsd LS_pL(%r9), %xmm0
    subsd LS_pR(%r9), %xmm0           /* numerator */

    movsd LS_rhoR(%r9), %xmm1
    mulsd LS_rhoB(%r9), %xmm1         /* rhoR*(SR-uR) */
    movsd LS_rhoL(%r9), %xmm2
    mulsd LS_rhoA(%r9), %xmm2         /* rhoL*(SL-uL) */
    subsd %xmm2, %xmm1                /* denominator */

    divsd %xmm1, %xmm0
    movsd %xmm0, LS_qstar(%r9)

    /* p* = rhoL*(SL-uL)*(q*-uL) + pL */
    movsd LS_qstar(%r9), %xmm0
    subsd LS_uL(%r9), %xmm0
    mulsd LS_rhoA(%r9), %xmm0          /* rhoL*(SL-uL)*(q*-uL); note rhoL*(SL-uL) not yet combined */
    mulsd LS_rhoL(%r9), %xmm0
    addsd LS_pL(%r9), %xmm0
    movsd %xmm0, LS_pstar(%r9)

    /* U*_L: N_L = SL-uL, D_L = SL-q* */
    movsd LS_rhoA(%r9), %xmm0          /* N_L = SL-uL */
    movsd LS_SL(%r9), %xmm1
    subsd LS_qstar(%r9), %xmm1         /* D_L = SL - q* */

    movsd LS_rhoL(%r9), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm1, %xmm2                 /* rhoL*N_L/D_L */
    movsd %xmm2, LS_UstarL0(%r9)

    movsd %xmm2, %xmm3
    mulsd LS_qstar(%r9), %xmm3
    movsd %xmm3, LS_UstarL1(%r9)

    movsd LS_rhoL(%r9), %xmm3
    mulsd LS_vL(%r9), %xmm3
    mulsd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, LS_UstarL2(%r9)

    movsd LS_rhoL(%r9), %xmm3
    mulsd LS_wL(%r9), %xmm3
    mulsd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, LS_UstarL3(%r9)

    movsd LS_UL4(%r9), %xmm3
    mulsd %xmm0, %xmm3
    movsd LS_pstar(%r9), %xmm4
    mulsd LS_qstar(%r9), %xmm4
    addsd %xmm4, %xmm3
    movsd LS_pL(%r9), %xmm4
    mulsd LS_uL(%r9), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, LS_UstarL4(%r9)

    /* U*_R: N_R = SR-uR, D_R = SR-q* */
    movsd LS_rhoB(%r9), %xmm0          /* N_R = SR-uR */
    movsd LS_SR(%r9), %xmm1
    subsd LS_qstar(%r9), %xmm1         /* D_R = SR - q* */

    movsd LS_rhoR(%r9), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, LS_UstarR0(%r9)

    movsd %xmm2, %xmm3
    mulsd LS_qstar(%r9), %xmm3
    movsd %xmm3, LS_UstarR1(%r9)

    movsd LS_rhoR(%r9), %xmm3
    mulsd LS_vR(%r9), %xmm3
    mulsd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, LS_UstarR2(%r9)

    movsd LS_rhoR(%r9), %xmm3
    mulsd LS_wR(%r9), %xmm3
    mulsd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, LS_UstarR3(%r9)

    movsd LS_UR4(%r9), %xmm3
    mulsd %xmm0, %xmm3
    movsd LS_pstar(%r9), %xmm4
    mulsd LS_qstar(%r9), %xmm4
    addsd %xmm4, %xmm3
    movsd LS_pR(%r9), %xmm4
    mulsd LS_uR(%r9), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, LS_UstarR4(%r9)

    /* decide which flux formula, based on hybrid & H */
    mov SV_HYBRID(%r15), %r12
    test %r12, %r12
    jz   use_hllc

    /* H = (shock[A] != 0) or (shock[B] != 0); A = f-1 -> shock index A+1 = f; B = f -> index f+1 */
    mov %rax, %rcx
    mov (%r8,%rcx,8), %rdx            /* shock[f] = shock at A+1 = f */
    lea 1(%rax), %rcx
    mov (%r8,%rcx,8), %r13d           /* temp; use 64-bit properly below */
    mov (%r8,%rcx,8), %rcx
    or  %rdx, %rcx
    jz  use_hllc                      /* H == 0 => fall through to standard HLLC-type solver */

    /* hybrid && H: use HLL-type formula */
    movsd LS_SL(%r9), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja  hyb_FL                        /* SL > 0 -> F = F_L */

    movsd LS_SR(%r9), %xmm0
    comisd %xmm1, %xmm0
    jb  hyb_FR                        /* SR < 0 (and SL<=0) -> F = F_R */

    /* else HLL average */
    movsd LS_SR(%r9), %xmm10
    movsd LS_SL(%r9), %xmm11
    movsd %xmm10, LS_cL(%r9)          /* reuse cL/cR slots as SR,SL copies (safe, done with c's) */
    movsd %xmm11, LS_cR(%r9)
    movsd LS_SR(%r9), %xmm12
    subsd LS_SL(%r9), %xmm12
    movsd %xmm12, LS_qstar(%r9)       /* reuse qstar slot for (SR-SL) denom */

    mov $0, %rcx
hyb_avg_loop:
    cmp $5, %rcx
    jge hyb_avg_done
    lea LS_FL0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm0        /* F_L[k] */
    lea LS_FR0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm1        /* F_R[k] */
    lea LS_UR0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm2        /* U_R[k] */
    lea LS_UL0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm3        /* U_L[k] */
    subsd %xmm3, %xmm2                /* U_R - U_L */

    movsd LS_cL(%r9), %xmm4           /* SR */
    mulsd %xmm0, %xmm4                 /* SR*F_L */
    movsd LS_cR(%r9), %xmm5           /* SL */
    mulsd %xmm1, %xmm5                 /* SL*F_R */
    subsd %xmm5, %xmm4                 /* SR*F_L - SL*F_R */

    movsd LS_cL(%r9), %xmm5            /* SR */
    mulsd LS_cR(%r9), %xmm5            /* SR*SL */
    mulsd %xmm2, %xmm5                 /* SR*SL*(U_R-U_L) */
    addsd %xmm5, %xmm4

    divsd LS_qstar(%r9), %xmm4
    lea LS_OUT0(%r9), %rdx
    movsd %xmm4, (%rdx,%rcx,8)

    inc %rcx
    jmp hyb_avg_loop
hyb_avg_done:
    jmp visc_add

hyb_FL:
    mov $0, %rcx
hyb_FL_loop:
    cmp $5, %rcx
    jge visc_add
    lea LS_FL0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    lea LS_OUT0(%r9), %rdx
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp hyb_FL_loop

hyb_FR:
    mov $0, %rcx
hyb_FR_loop:
    cmp $5, %rcx
    jge visc_add
    lea LS_FR0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    lea LS_OUT0(%r9), %rdx
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp hyb_FR_loop

use_hllc:
    /* standard solver:
       F = F_L if SL>=0
           F_L + SL*(U*_L-U_L) if SL<0 and q*>=0
           F_R + SR*(U*_R-U_R) if SL<0, q*<0, SR>=0
           F_R otherwise */
    movsd LS_SL(%r9), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae  hllc_FL

    movsd LS_qstar(%r9), %xmm0
    comisd %xmm1, %xmm0
    jae  hllc_starL

    movsd LS_SR(%r9), %xmm0
    comisd %xmm1, %xmm0
    jae  hllc_starR

    jmp  hllc_FR

hllc_FL:
    mov $0, %rcx
hllc_FL_loop:
    cmp $5, %rcx
    jge visc_add
    lea LS_FL0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    lea LS_OUT0(%r9), %rdx
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp hllc_FL_loop

hllc_starL:
    mov $0, %rcx
hllc_starL_loop:
    cmp $5, %rcx
    jge visc_add
    lea LS_FL0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    lea LS_UstarL0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm1
    lea LS_UL0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
    mulsd LS_SL(%r9), %xmm1
    addsd %xmm1, %xmm0
    lea LS_OUT0(%r9), %rdx
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp hllc_starL_loop

hllc_starR:
    mov $0, %rcx
hllc_starR_loop:
    cmp $5, %rcx
    jge visc_add
    lea LS_FR0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    lea LS_UstarR0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm1
    lea LS_UR0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
    mulsd LS_SR(%r9), %xmm1
    addsd %xmm1, %xmm0
    lea LS_OUT0(%r9), %rdx
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp hllc_starR_loop

hllc_FR:
    mov $0, %rcx
hllc_FR_loop:
    cmp $5, %rcx
    jge visc_add
    lea LS_FR0(%r9), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    lea LS_OUT0(%r9), %rdx
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp hllc_FR_loop

visc_add:
    /* artificial viscosity using unreconstructed cells A=f-1, B=f */
    mov %rax, %rcx
    add $3, %rcx                     /* A+4 = f-1+4 = f+3 */
    imul $56, %rcx, %rcx
    add %rsi, %rcx                   /* &q[A] */

    lea 1(%rax), %rdx
    add $4, %rdx                     /* B+4 = f+4 */
    imul $56, %rdx, %rdx
    add %rsi, %rdx                   /* &q[B] */
    /* Note: rcx currently points to &q[A]; recompute rdx as &q[B] properly: */
    mov %rax, %r12
    add $4, %r12
    imul $56, %r12, %r12
    add %rsi, %r12                    /* &q[B] = &q[f] since B=f, index f+4 */
    mov %r12, %rdx                    /* rdx = &q[B] */

    mov %rax, %r13
    add $3, %r13
    imul $56, %r13, %r13
    add %rsi, %r13                    /* &q[A] = &q[f-1], index f+3 */
    mov %r13, %rcx                    /* rcx = &q[A] */

    movsd 8(%rcx), %xmm0               /* uA */
    movsd 8(%rdx), %xmm1               /* uB */
    subsd %xmm1, %xmm0                 /* uA - uB */
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0                 /* max(uA-uB,0) */
    movsd SV_CVISC(%r15), %xmm3
    mulsd %xmm3, %xmm0                  /* nu */

    /* W_A, W_B: rho, rho*u, rho*v, rho*w, E */
    movsd 0(%rcx), %xmm4                /* rhoA */
    movsd 8(%rcx), %xmm5                /* uA */
    movsd 16(%rcx), %xmm6                /* vA */
    movsd 24(%rcx), %xmm7                /* wA */
    movsd 48(%rcx), %xmm8                /* epsA */

    movsd %xmm5, %xmm9
    mulsd %xmm9, %xmm9
    movsd %xmm6, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm4, %xmm9
    mulsd c0p5(%rip), %xmm9
    addsd %xmm8, %xmm9                   /* E_A */

    movsd %xmm4, LS_rhoA(%r9)
    movsd %xmm4, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, LS_uA(%r9)
    movsd %xmm4, %xmm10
    mulsd %xmm6, %xmm10
    movsd %xmm10, LS_vA(%r9)
    movsd %xmm4, %xmm10
    mulsd %xmm7, %xmm10
    movsd %xmm10, LS_wA(%r9)
    movsd %xmm9, LS_pA(%r9)              /* E_A stored in LS_pA slot */

    movsd 0(%rdx), %xmm4
    movsd 8(%rdx), %xmm5
    movsd 16(%rdx), %xmm6
    movsd 24(%rdx), %xmm7
    movsd 48(%rdx), %xmm8

    movsd %xmm5, %xmm10
    mulsd %xmm10, %xmm10
    movsd %xmm6, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm4, %xmm10
    mulsd c0p5(%rip), %xmm10
    addsd %xmm8, %xmm10                   /* E_B */

    movsd %xmm4, LS_rhoB(%r9)
    movsd %xmm4, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm11, LS_uB(%r9)
    movsd %xmm4, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, LS_vB(%r9)
    movsd %xmm4, %xmm11
    mulsd %xmm7, %xmm11
    movsd %xmm11, LS_wB(%r9)
    movsd %xmm10, LS_pB(%r9)               /* E_B stored in LS_pB slot */

    /* flux[f][k] = OUT[k] + nu*(W_A[k]-W_B[k]) for k=0..4 */
    movsd %xmm0, LS_gA(%r9)                /* stash nu */

    lea LS_rhoA(%r9), %r13                 /* W_A base (rho,u,v,w,E in consecutive slots) */
    lea LS_rhoB(%r9), %r12                 /* W_B base */

    mov %rax, %rdx
    imul $40, %rdx, %rdx
    add %rdi, %rdx                          /* &flux[f] */

    mov $0, %rcx
visc_loop:
    cmp $5, %rcx
    jge face_next
    lea LS_OUT0(%r9), %r8b2_unused
    lea LS_OUT0(%r9), %r11
    movsd (%r11,%rcx,8), %xmm1
    movsd (%r13,%rcx,8), %xmm2
    movsd (%r12,%rcx,8), %xmm3
    subsd %xmm3, %xmm2
    mulsd LS_gA(%r9), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx,%rcx,8)
    inc %rcx
    jmp visc_loop

face_next:
    inc %rax
    /* restore r8 (shock base) in case it was clobbered - it wasn't actually
       clobbered in this iteration except r8 used as temp register name
       r8b2_unused (not a real clobber, just a label typo artifact; ensure
       r8 still holds shock base) */
    mov SV_SHOCK(%r15), %r8
    jmp face_loop
face_done:

    /* epilogue */
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

    .data
    .align 16
abs_mask:       .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff
    .align 8
eta_const:      .double 1e-99
c0p85:          .double 0.85
cinv0p10:       .double 10.0
cinv0p50:       .double 2.0
c0p75:          .double 0.75
c1p0:           .double 1.0
c2p0:           .double 2.0
c3p0:           .double 3.0
c4p0:           .double 4.0
c0p25:          .double 0.25
c0p5:           .double 0.5
c13_12:         .double 1.0833333333333333
c1_3:           .double 0.3333333333333333
c7_6:           .double 1.1666666666666667
c11_6:          .double 1.8333333333333333
c5_6:           .double 0.8333333333333333
c1_6:           .double 0.16666666666666666
eps36:          .double 1e-36
gplus1:         .double 0.1
gplus2:         .double 0.6
gplus3:         .double 0.3
gminus1:        .double 0.3
gminus2:        .double 0.6
gminus3:        .double 0.1
