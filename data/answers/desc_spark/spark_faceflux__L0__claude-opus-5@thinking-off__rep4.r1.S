/* spark_faceflux: x86-64 AT&T syntax, SSE2/AVX
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
 * FP args:      xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 */

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

/* ---------------- stack frame layout (relative to %rbp) ----------------
 * -8 .. -40 hold the saved callee-saved registers (rbx,r12,r13,r14,r15),
 * so every frame slot lives below -40.
 */
#define F_PREVP   -128       /* 7 doubles */
#define F_QM      -192       /* 7 doubles */
#define F_QP      -256       /* 7 doubles */
#define F_UL      -320       /* 5 doubles */
#define F_UR      -384       /* 5 doubles */
#define F_FL      -448       /* 5 doubles */
#define F_FR      -512       /* 5 doubles */
#define F_US      -576       /* 5 doubles */
#define F_TINY    -584
#define F_SDENS   -592
#define F_SPRES   -600
#define F_CVISC   -608
#define F_FLUX    -616
#define F_N       -624
#define F_Q       -632
#define F_SHOCK   -640
#define F_HYBRID  -648
#define F_C       -656
#define F_FPTR    -664
#define F_HLL     -672
#define F_SCR     -720       /* 4 doubles: -720,-712,-704,-696 */

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $896, %rsp
    andq    $-32, %rsp          /* frame is referenced through %rbp */

    movq    %rdi, F_N(%rbp)
    movq    %rsi, F_Q(%rbp)
    movq    %rdx, F_SHOCK(%rbp)
    movq    %rcx, F_HYBRID(%rbp)
    movq    %r8,  F_FLUX(%rbp)
    vmovsd  %xmm0, F_TINY(%rbp)
    vmovsd  %xmm1, F_SDENS(%rbp)
    vmovsd  %xmm2, F_SPRES(%rbp)
    vmovsd  %xmm3, F_CVISC(%rbp)

    /* c = -1 */
    movq    $-1, F_C(%rbp)

.Lmain_loop:
    movq    F_C(%rbp), %rax
    cmpq    F_N(%rbp), %rax
    jg      .Ldone

    /* ---- flattening(q, c) ---- */
    movq    F_C(%rbp), %r12         /* r12 = c */
    call    .Lflattening            /* result in %xmm15 */
    vmovsd  %xmm15, F_SCR(%rbp)

    /* ---- reconstruct(q, c, f, smalldens, smallpres, qm, qp) ---- */
    call    .Lreconstruct

    movq    F_C(%rbp), %rax
    testq   %rax, %rax
    js      .Lskip_face

    /* --------- hll flag = hybrid && (shock[c] || shock[c+1]) --------- */
    xorl    %r8d, %r8d
    movq    F_HYBRID(%rbp), %rax
    testq   %rax, %rax
    je      .Lhll_set
    movq    F_SHOCK(%rbp), %rsi
    movq    F_C(%rbp), %rcx
    movq    (%rsi,%rcx,8), %rax
    orq     8(%rsi,%rcx,8), %rax
    je      .Lhll_set
    movl    $1, %r8d
.Lhll_set:
    movq    %r8, F_HLL(%rbp)

    /* F = flux + 5*c */
    movq    F_C(%rbp), %rax
    leaq    (%rax,%rax,4), %rax
    shlq    $3, %rax
    addq    F_FLUX(%rbp), %rax
    movq    %rax, F_FPTR(%rbp)

    /* riemann(prevp, qm, hll, tiny, F) */
    leaq    F_PREVP(%rbp), %r13     /* L */
    leaq    F_QM(%rbp), %r14        /* R */
    movq    F_FPTR(%rbp), %r15      /* F */
    call    .Lriemann

    /* ---------- artificial viscosity ---------- */
    movq    F_C(%rbp), %rax
    addq    $4, %rax
    imulq   $7, %rax, %rbx
    shlq    $3, %rbx
    addq    F_Q(%rbp), %rbx         /* rbx = b = &Q(c,0) */
    leaq    -56(%rbx), %r10         /* r10 = a = &Q(c-1,0) */

    /* d = -(b[VELX] - a[VELX]) ; avisc = cvisc * max(d,0) */
    vmovsd  8(%r10), %xmm0
    vsubsd  8(%rbx), %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  F_CVISC(%rbp), %xmm0, %xmm14    /* avisc */

    /* ea = a[DENS]*0.5*(u2) + a[RHOE] */
    vmovsd  8(%r10), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  16(%r10), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%r10), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0             /* u2a */
    vmovsd  (%r10), %xmm1
    vmulsd  .LC_half(%rip), %xmm1, %xmm1    /* a0*0.5 */
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  48(%r10), %xmm1, %xmm12         /* ea */

    /* eb */
    vmovsd  8(%rbx), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  16(%rbx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%rbx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbx), %xmm1
    vmulsd  .LC_half(%rip), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  48(%rbx), %xmm1, %xmm13         /* eb */

    movq    F_FPTR(%rbp), %r15

    /* F[0] += avisc*(a0-b0) */
    vmovsd  (%r10), %xmm0
    vsubsd  (%rbx), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  (%r15), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)

    /* F[1] += avisc*(a0*a1 - b0*b1) */
    vmovsd  (%r10), %xmm0
    vmulsd  8(%r10), %xmm0, %xmm0
    vmovsd  (%rbx), %xmm1
    vmulsd  8(%rbx), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  8(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r15)

    /* F[2] */
    vmovsd  (%r10), %xmm0
    vmulsd  16(%r10), %xmm0, %xmm0
    vmovsd  (%rbx), %xmm1
    vmulsd  16(%rbx), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  16(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, 16(%r15)

    /* F[3] */
    vmovsd  (%r10), %xmm0
    vmulsd  24(%r10), %xmm0, %xmm0
    vmovsd  (%rbx), %xmm1
    vmulsd  24(%rbx), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  24(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, 24(%r15)

    /* F[4] += avisc*(ea-eb) */
    vsubsd  %xmm13, %xmm12, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  32(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r15)

.Lskip_face:
    /* prevp[v] = qp[v] for v in 0..6 */
    vmovupd F_QP(%rbp), %ymm0
    vmovupd %ymm0, F_PREVP(%rbp)
    vmovupd F_QP+24(%rbp), %ymm0
    vmovupd %ymm0, F_PREVP+24(%rbp)

    incq    F_C(%rbp)
    jmp     .Lmain_loop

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

/* =====================================================================
 *  flattening: input %r12 = i.  Result -> %xmm15
 * ===================================================================== */
.Lflattening:
    movq    F_Q(%rbp), %rsi
    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rax, %rsi              /* rsi = &Q(i,0) */

    vmovsd  .LC_one(%rip), %xmm15   /* m = 1.0 */

    movq    $-56, %r9               /* byte offset of ii relative to i */
    movl    $3, %r10d

.Lflat_loop:
    leaq    (%rsi,%r9), %r11        /* r11 = &Q(ii,0) */

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    vmovsd  56+32(%r11), %xmm0
    vsubsd  -56+32(%r11), %xmm0, %xmm0
    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    vmovsd  112+32(%r11), %xmm1
    vsubsd  -112+32(%r11), %xmm1, %xmm1

    vandpd  .LC_absmask(%rip), %xmm0, %xmm0   /* ad  */
    vandpd  .LC_absmask(%rip), %xmm1, %xmm1   /* ad2 */

    vmovsd  .LC_1em99(%rip), %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1             /* max(ad2,1e-99) */
    vdivsd  %xmm1, %xmm0, %xmm3             /* beta */

    /* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) */
    vmovsd  40(%r11), %xmm4
    vmulsd  32(%r11), %xmm4, %xmm4
    vdivsd  %xmm4, %xmm0, %xmm4             /* z */

    /* f = (0.85 - beta)/(0.85-0.75), clamped to [0,1] */
    vmovsd  .LC_085(%rip), %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vdivsd  .LC_d010(%rip), %xmm5, %xmm5
    vminsd  .LC_one(%rip), %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vmaxsd  %xmm6, %xmm5, %xmm5             /* f */

    /* if (Q(ii+1,VELX) < Q(ii-1,VELX)) ... else f = 1.0 */
    vmovsd  56+8(%r11), %xmm7
    vmovsd  -56+8(%r11), %xmm8
    vcomisd %xmm7, %xmm8                    /* Q(ii-1) vs Q(ii+1) */
    jbe     .Lflat_else
    vmovsd  .LC_075(%rip), %xmm9
    vsubsd  %xmm4, %xmm9, %xmm9
    vmulsd  .LC_two(%rip), %xmm9, %xmm9     /* /(0.75-0.25) == *2 */
    vminsd  .LC_one(%rip), %xmm9, %xmm9
    vmaxsd  %xmm9, %xmm5, %xmm5             /* f = f > fz ? f : fz */
    jmp     .Lflat_have_f
.Lflat_else:
    vmovsd  .LC_one(%rip), %xmm5
.Lflat_have_f:
    vminsd  %xmm5, %xmm15, %xmm15           /* m = m < f ? m : f */

    addq    $56, %r9
    decl    %r10d
    jne     .Lflat_loop
    ret

/* =====================================================================
 *  reconstruct: %r12 = i, f in F_SCR(%rbp); writes F_QM, F_QP
 * ===================================================================== */
.Lreconstruct:
    movq    F_Q(%rbp), %rsi
    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rax, %rsi              /* rsi = &Q(i,0) */

    vmovsd  F_SCR(%rbp), %xmm14     /* f */
    vmovsd  .LC_one(%rip), %xmm13
    vsubsd  %xmm14, %xmm13, %xmm13  /* 1 - f */

    xorl    %r10d, %r10d            /* v = 0 */
.Lrec_loop:
    leaq    (%rsi,%r10,8), %r11     /* &Q(i,v) */

    vmovsd  -112(%r11), %xmm0       /* s0 */
    vmovsd  -56(%r11), %xmm1        /* s1 */
    vmovsd  (%r11), %xmm2           /* s2 */
    vmovsd  56(%r11), %xmm3         /* s3 */
    vmovsd  112(%r11), %xmm4        /* s4 */

    /* b1 */
    vmovsd  .LC_two(%rip), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5     /* t = s0 - 2 s1 + s2 */
    vmovsd  .LC_four(%rip), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmovsd  .LC_three(%rip), %xmm9
    vmulsd  %xmm2, %xmm9, %xmm10
    vaddsd  %xmm10, %xmm6, %xmm6    /* u = s0 - 4 s1 + 3 s2 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm11    /* b1 */

    /* b2 */
    vmulsd  %xmm2, %xmm7, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5     /* t = s1 - 2 s2 + s3 */
    vsubsd  %xmm3, %xmm1, %xmm6     /* u = s1 - s3 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm12    /* b2 */

    /* b3 */
    vmulsd  %xmm3, %xmm7, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5     /* t = s2 - 2 s3 + s4 */
    vmulsd  %xmm2, %xmm9, %xmm6     /* 3 s2 */
    vmulsd  %xmm3, %xmm8, %xmm10    /* 4 s3 */
    vsubsd  %xmm10, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6     /* u = 3 s2 - 4 s3 + s4 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm15    /* b3 */

    /* tau = |b1 - b3| */
    vsubsd  %xmm15, %xmm11, %xmm5
    vandpd  .LC_absmask(%rip), %xmm5, %xmm5

    vmovsd  .LC_1em36(%rip), %xmm6
    vmovsd  .LC_one(%rip), %xmm7

    vaddsd  %xmm6, %xmm11, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm11    /* b1 */

    vaddsd  %xmm6, %xmm12, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm12    /* b2 */

    vaddsd  %xmm6, %xmm15, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm15    /* b3 */

    /* ---- up ---- */
    vmulsd  .LC_01(%rip), %xmm11, %xmm5     /* a1 = .1*b1 */
    vmulsd  .LC_06(%rip), %xmm12, %xmm6     /* a2 = .6*b2 */
    vmulsd  .LC_03(%rip), %xmm15, %xmm7     /* a3 = .3*b3 */
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  .LC_one(%rip), %xmm9
    vdivsd  %xmm8, %xmm9, %xmm8             /* inv */
    vmulsd  %xmm8, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm8, %xmm7, %xmm7

    /* p1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
    vmulsd  .LC_2_6(%rip), %xmm0, %xmm9
    vmovsd  .LC_m7_6(%rip), %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  .LC_11_6(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm5, %xmm9, %xmm9

    /* p2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
    vmovsd  .LC_m1_6(%rip), %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  .LC_5_6(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmovsd  .LC_2_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9

    /* p3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
    vmovsd  .LC_2_6(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vmovsd  .LC_5_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmovsd  .LC_m1_6(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9            /* up (raw) */

    vmulsd  %xmm14, %xmm9, %xmm9
    vmulsd  %xmm13, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9            /* up */
    vmovsd  %xmm9, F_SCR+8(%rbp)

    /* ---- um ---- */
    vmulsd  .LC_03(%rip), %xmm11, %xmm5     /* a1 = .3*b1 */
    vmulsd  .LC_06(%rip), %xmm12, %xmm6
    vmulsd  .LC_01(%rip), %xmm15, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  .LC_one(%rip), %xmm9
    vdivsd  %xmm8, %xmm9, %xmm8
    vmulsd  %xmm8, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm8, %xmm7, %xmm7

    /* m1 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
    vmovsd  .LC_m1_6(%rip), %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmovsd  .LC_5_6(%rip), %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  .LC_2_6(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm5, %xmm9, %xmm9

    /* m2 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
    vmovsd  .LC_2_6(%rip), %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  .LC_5_6(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmovsd  .LC_m1_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9

    /* m3 = 11/6 s2 - 7/6 s3 + 2/6 s4 */
    vmovsd  .LC_11_6(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vmovsd  .LC_m7_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmovsd  .LC_2_6(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9            /* um (raw) */

    vmulsd  %xmm14, %xmm9, %xmm9
    vmulsd  %xmm13, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm10           /* um */

    vmovsd  F_SCR+8(%rbp), %xmm9            /* up */

    /* if ((up - s2)*(s2 - um) <= 0.0) { up = s2; um = s2; } */
    vsubsd  %xmm2, %xmm9, %xmm5
    vsubsd  %xmm10, %xmm2, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vcomisd %xmm6, %xmm5
    jp      .Lrec_store                     /* NaN: comparison false -> keep */
    ja      .Lrec_store                     /* prod > 0 -> keep */
    vmovapd %xmm2, %xmm9
    vmovapd %xmm2, %xmm10
.Lrec_store:
    leaq    F_QP(%rbp), %rax
    vmovsd  %xmm9, (%rax,%r10,8)
    leaq    F_QM(%rbp), %rax
    vmovsd  %xmm10, (%rax,%r10,8)

    incq    %r10
    cmpq    $7, %r10
    jb      .Lrec_loop

    /* clamps */
    leaq    F_QP(%rbp), %rax
    vmovsd  F_SDENS(%rbp), %xmm0
    vmovsd  (%rax), %xmm1
    vcomisd %xmm0, %xmm1
    jae     1f
    vmovsd  %xmm0, (%rax)
1:
    vmovsd  F_SPRES(%rbp), %xmm0
    vmovsd  32(%rax), %xmm1
    vcomisd %xmm0, %xmm1
    jae     2f
    vmovsd  %xmm0, 32(%rax)
2:
    leaq    F_QM(%rbp), %rax
    vmovsd  F_SDENS(%rbp), %xmm0
    vmovsd  (%rax), %xmm1
    vcomisd %xmm0, %xmm1
    jae     3f
    vmovsd  %xmm0, (%rax)
3:
    vmovsd  F_SPRES(%rbp), %xmm0
    vmovsd  32(%rax), %xmm1
    vcomisd %xmm0, %xmm1
    jae     4f
    vmovsd  %xmm0, 32(%rax)
4:
    ret

/* =====================================================================
 *  riemann: %r13 = L, %r14 = R, F_HLL(%rbp) = hll, %r15 = F
 * ===================================================================== */
.Lriemann:
    vmovsd  (%r13), %xmm0           /* rL */
    vmovsd  8(%r13), %xmm1          /* uL */
    vmovsd  32(%r13), %xmm2         /* pL */
    vmovsd  (%r14), %xmm3           /* rR */
    vmovsd  8(%r14), %xmm4          /* uR */
    vmovsd  32(%r14), %xmm5         /* pR */

    /* degenerate check */
    vmovsd  F_TINY(%rbp), %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7

    vcomisd %xmm0, %xmm6            /* tiny > rL ? */
    jbe     .Lrm_c2
    vcomisd %xmm7, %xmm0            /* rL > 0 ? */
    ja      .Lrm_zero
.Lrm_c2:
    vcomisd %xmm3, %xmm6
    jbe     .Lrm_c3
    vcomisd %xmm7, %xmm3
    ja      .Lrm_zero
.Lrm_c3:
    vcomisd %xmm2, %xmm6
    jbe     .Lrm_c4
    vcomisd %xmm7, %xmm2
    ja      .Lrm_zero
.Lrm_c4:
    vcomisd %xmm5, %xmm6
    jbe     .Lrm_main
    vcomisd %xmm7, %xmm5
    ja      .Lrm_zero
    jmp     .Lrm_main

.Lrm_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)
    vmovsd  %xmm0, 8(%r15)
    vmovsd  %xmm0, 16(%r15)
    vmovsd  %xmm0, 24(%r15)
    vmovsd  %xmm0, 32(%r15)
    ret

.Lrm_main:
    /* cL, cR */
    vmovsd  40(%r13), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vdivsd  %xmm0, %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6     /* cL */
    vmovsd  40(%r14), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vdivsd  %xmm3, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7     /* cR */

    /* SL, SR */
    vsubsd  %xmm6, %xmm1, %xmm8
    vsubsd  %xmm7, %xmm4, %xmm9
    vminsd  %xmm9, %xmm8, %xmm8     /* SL */
    vaddsd  %xmm6, %xmm1, %xmm9
    vaddsd  %xmm7, %xmm4, %xmm10
    vmaxsd  %xmm10, %xmm9, %xmm9    /* SR */
    vmovsd  %xmm8, F_SCR+16(%rbp)
    vmovsd  %xmm9, F_SCR+24(%rbp)

    /* u2L, UL */
    vmovsd  8(%r13), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm11
    vmovsd  16(%r13), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  24(%r13), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11  /* u2L */

    leaq    F_UL(%rbp), %rax
    vmovsd  %xmm0, (%rax)
    vmovsd  8(%r13), %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vmovsd  %xmm12, 8(%rax)
    vmovsd  16(%r13), %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vmovsd  %xmm12, 16(%rax)
    vmovsd  24(%r13), %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vmovsd  %xmm12, 24(%rax)
    vmulsd  .LC_half(%rip), %xmm0, %xmm12
    vmulsd  %xmm11, %xmm12, %xmm12
    vaddsd  48(%r13), %xmm12, %xmm12
    vmovsd  %xmm12, 32(%rax)        /* UL[4] */

    /* u2R, UR */
    vmovsd  8(%r14), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm11
    vmovsd  16(%r14), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm13
    vaddsd  %xmm13, %xmm11, %xmm11
    vmovsd  24(%r14), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm13
    vaddsd  %xmm13, %xmm11, %xmm11  /* u2R */

    leaq    F_UR(%rbp), %rax
    vmovsd  %xmm3, (%rax)
    vmovsd  8(%r14), %xmm13
    vmulsd  %xmm3, %xmm13, %xmm13
    vmovsd  %xmm13, 8(%rax)
    vmovsd  16(%r14), %xmm13
    vmulsd  %xmm3, %xmm13, %xmm13
    vmovsd  %xmm13, 16(%rax)
    vmovsd  24(%r14), %xmm13
    vmulsd  %xmm3, %xmm13, %xmm13
    vmovsd  %xmm13, 24(%rax)
    vmulsd  .LC_half(%rip), %xmm3, %xmm13
    vmulsd  %xmm11, %xmm13, %xmm13
    vaddsd  48(%r14), %xmm13, %xmm13
    vmovsd  %xmm13, 32(%rax)        /* UR[4] */

    /* FL */
    leaq    F_FL(%rbp), %rax
    vmulsd  %xmm1, %xmm0, %xmm10    /* FL0 = rL*uL */
    vmovsd  %xmm10, (%rax)
    vmulsd  %xmm1, %xmm10, %xmm11
    vaddsd  %xmm2, %xmm11, %xmm11
    vmovsd  %xmm11, 8(%rax)
    vmovsd  16(%r13), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vmovsd  %xmm11, 16(%rax)
    vmovsd  24(%r13), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vmovsd  %xmm11, 24(%rax)
    vaddsd  %xmm2, %xmm12, %xmm11   /* UL[4] + pL */
    vmulsd  %xmm1, %xmm11, %xmm11
    vmovsd  %xmm11, 32(%rax)

    /* FR */
    leaq    F_FR(%rbp), %rax
    vmulsd  %xmm4, %xmm3, %xmm10    /* FR0 = rR*uR */
    vmovsd  %xmm10, (%rax)
    vmulsd  %xmm4, %xmm10, %xmm11
    vaddsd  %xmm5, %xmm11, %xmm11
    vmovsd  %xmm11, 8(%rax)
    vmovsd  16(%r14), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vmovsd  %xmm11, 16(%rax)
    vmovsd  24(%r14), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vmovsd  %xmm11, 24(%rax)
    vaddsd  %xmm5, %xmm13, %xmm11   /* UR[4] + pR */
    vmulsd  %xmm4, %xmm11, %xmm11
    vmovsd  %xmm11, 32(%rax)

    /* reload SL, SR */
    vmovsd  F_SCR+16(%rbp), %xmm8
    vmovsd  F_SCR+24(%rbp), %xmm9
    vxorpd  %xmm6, %xmm6, %xmm6

    cmpq    $0, F_HLL(%rbp)
    je      .Lrm_hllc

    /* ---------------- HLL ---------------- */
    vcomisd %xmm6, %xmm8            /* SL > 0 ? */
    ja      .Lrm_copyFL
    vcomisd %xmm9, %xmm6            /* SR < 0 ? */
    ja      .Lrm_copyFR
    vsubsd  %xmm8, %xmm9, %xmm10    /* SR - SL */
    vmulsd  %xmm8, %xmm9, %xmm11    /* SR*SL */
    leaq    F_FL(%rbp), %rsi
    leaq    F_FR(%rbp), %rdi
    leaq    F_UL(%rbp), %rcx
    leaq    F_UR(%rbp), %rdx
    xorl    %eax, %eax
.Lrm_hll_loop:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0     /* SR*FL */
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1     /* SL*FR */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vsubsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm10, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lrm_hll_loop
    ret

.Lrm_copyFL:
    leaq    F_FL(%rbp), %rsi
    jmp     .Lrm_copy5
.Lrm_copyFR:
    leaq    F_FR(%rbp), %rsi
.Lrm_copy5:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%r15)
    vmovsd  8(%rsi), %xmm0
    vmovsd  %xmm0, 8(%r15)
    vmovsd  16(%rsi), %xmm0
    vmovsd  %xmm0, 16(%r15)
    vmovsd  24(%rsi), %xmm0
    vmovsd  %xmm0, 24(%r15)
    vmovsd  32(%rsi), %xmm0
    vmovsd  %xmm0, 32(%r15)
    ret

/* ---------------- HLLC ---------------- */
.Lrm_hllc:
    /* if (SL >= 0) F = FL */
    vcomisd %xmm6, %xmm8
    jae     .Lrm_copyFL

    vsubsd  %xmm4, %xmm9, %xmm10    /* nR = SR - uR */
    vsubsd  %xmm1, %xmm8, %xmm11    /* nL = SL - uL */
    vmulsd  %xmm10, %xmm3, %xmm12   /* rR*nR */
    vmulsd  %xmm11, %xmm0, %xmm13   /* rL*nL */

    vmulsd  %xmm4, %xmm3, %xmm7     /* rR*uR */
    vmulsd  %xmm10, %xmm7, %xmm7    /* rR*uR*(SR-uR) */
    vmulsd  %xmm1, %xmm0, %xmm15    /* rL*uL */
    vmulsd  %xmm11, %xmm15, %xmm15  /* rL*uL*(SL-uL) */
    vsubsd  %xmm15, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm5, %xmm7, %xmm7     /* numerator */
    vsubsd  %xmm13, %xmm12, %xmm15  /* denominator */
    vdivsd  %xmm15, %xmm7, %xmm14   /* qs */

    /* ps = rL*nL*(qs-uL) + pL */
    vsubsd  %xmm1, %xmm14, %xmm15
    vmulsd  %xmm13, %xmm15, %xmm15
    vaddsd  %xmm2, %xmm15, %xmm15   /* ps */

    vsubsd  %xmm14, %xmm8, %xmm12   /* dL = SL - qs */
    vsubsd  %xmm14, %xmm9, %xmm13   /* dR = SR - qs */

    vcomisd %xmm6, %xmm14           /* qs >= 0 ? */
    jae     .Lrm_star_L
    vcomisd %xmm6, %xmm9            /* SR >= 0 ? */
    jae     .Lrm_star_R
    jmp     .Lrm_copyFR

.Lrm_star_L:
    vmovapd %xmm8, %xmm7            /* S = SL */
    vmulsd  %xmm14, %xmm15, %xmm3   /* ps*qs */
    vmulsd  %xmm1, %xmm2, %xmm0     /* pL*uL */
    vsubsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm12, %xmm3, %xmm3    /* extra */
    vmovapd %xmm11, %xmm4           /* n = nL */
    vmovapd %xmm12, %xmm5           /* d = dL */
    leaq    F_UL(%rbp), %rcx
    leaq    F_FL(%rbp), %rsi
    jmp     .Lrm_star_common

.Lrm_star_R:
    vmovapd %xmm9, %xmm7            /* S = SR */
    vmulsd  %xmm14, %xmm15, %xmm3   /* ps*qs */
    vmulsd  %xmm4, %xmm5, %xmm0     /* pR*uR */
    vsubsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm13, %xmm3, %xmm3    /* extra */
    vmovapd %xmm10, %xmm4           /* n = nR */
    vmovapd %xmm13, %xmm5           /* d = dR */
    leaq    F_UR(%rbp), %rcx
    leaq    F_FR(%rbp), %rsi

.Lrm_star_common:
    leaq    F_US(%rbp), %rdx
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    vmulsd  %xmm14, %xmm0, %xmm1
    vmovsd  %xmm1, 8(%rdx)
    vmovsd  16(%rcx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rdx)
    vmovsd  24(%rcx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rdx)
    vmovsd  32(%rcx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rdx)

    /* F[v] = FF[v] + S*(US[v]-U[v]) */
    xorl    %eax, %eax
.Lrm_star_loop:
    vmovsd  (%rdx,%rax,8), %xmm0
    vsubsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lrm_star_loop
    ret

    .size spark_faceflux, .-spark_faceflux

/* ======================== constants ======================== */
    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC_one:      .double 1.0
.LC_two:      .double 2.0
.LC_three:    .double 3.0
.LC_four:     .double 4.0
.LC_half:     .double 0.5
.LC_quarter:  .double 0.25
.LC_1em36:    .double 1.0e-36
.LC_1em99:    .double 1.0e-99
.LC_085:      .double 0.85
.LC_075:      .double 0.75
.LC_01:       .double 0.1
.LC_03:       .double 0.3
.LC_06:       .double 0.6
.LC_d010:     .quad 0x3FB9999999999998   /* 0.85 - 0.75 (exact) */
.LC_13_12:    .quad 0x3FF1555555555555   /* 13.0/12.0 */
.LC_2_6:      .quad 0x3FD5555555555555   /* 2.0/6.0 */
.LC_5_6:      .quad 0x3FEAAAAAAAAAAAAB   /* 5.0/6.0 */
.LC_11_6:     .quad 0x3FFD555555555555   /* 11.0/6.0 */
.LC_m1_6:     .quad 0xBFC5555555555555   /* -1.0/6.0 */
.LC_m7_6:     .quad 0xBFF2AAAAAAAAAAAB   /* -7.0/6.0 */
