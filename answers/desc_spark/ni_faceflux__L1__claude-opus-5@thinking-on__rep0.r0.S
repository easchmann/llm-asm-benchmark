/* ni_faceflux: WENO-Z reconstruction + HLL/HLLC Riemann flux + artificial viscosity
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 * xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *
 * Stack frame layout (offsets from %rsp):
 *    0 .. 55    prevR[7]   (right state of cell c-1)
 *   56 ..111    curL[7]    (left  state of cell c)
 *  112 ..167    curR[7]    (right state of cell c)
 *  168          tiny
 *  176          smalldens
 *  184          smallpres
 *  192          cvisc
 *  200          flat[c]
 *  224,232,240  R1,R2,R3
 *  248,256,264  L1,L2,L3
 *  272,280,288  b1,b2,b3
 *  296          scratch (r)
 *  304 ..343    UL[5]  (also C_A for viscosity)
 *  344 ..383    UR[5]  (also C_B for viscosity)
 *  384 ..423    FL[5]
 *  424 ..463    FR[5]
 *  464 ..503    F[5]
 *  504          SL
 *  512          SR
 */

    .text

/* conserved vector from a face state stored at stack offset \sb -> \db */
    .macro MKU sb, db
    vmovsd  \sb+0(%rsp), %xmm0          /* rho */
    vmovsd  \sb+8(%rsp), %xmm1          /* u   */
    vmovsd  \sb+16(%rsp), %xmm2         /* v   */
    vmovsd  \sb+24(%rsp), %xmm3         /* w   */
    vmovsd  %xmm0, \db+0(%rsp)
    vmulsd  %xmm0, %xmm1, %xmm4
    vmovsd  %xmm4, \db+8(%rsp)
    vmulsd  %xmm0, %xmm2, %xmm4
    vmovsd  %xmm4, \db+16(%rsp)
    vmulsd  %xmm0, %xmm3, %xmm4
    vmovsd  %xmm4, \db+24(%rsp)
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LChalf(%rip), %xmm0, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  \sb+48(%rsp), %xmm6, %xmm6
    vmovsd  %xmm6, \db+32(%rsp)
    .endm

/* physical flux from state \sb and conserved \ub -> \fb */
    .macro MKF sb, ub, fb
    vmovsd  \sb+8(%rsp), %xmm1          /* u */
    vmovsd  \sb+32(%rsp), %xmm2         /* p */
    vmovsd  \ub+0(%rsp), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, \fb+0(%rsp)
    vmovsd  \ub+8(%rsp), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, \fb+8(%rsp)
    vmovsd  \ub+16(%rsp), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, \fb+16(%rsp)
    vmovsd  \ub+24(%rsp), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, \fb+24(%rsp)
    vmovsd  \ub+32(%rsp), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, \fb+32(%rsp)
    .endm

/* conserved vector from a q cell at %r12+\roff -> \db  (clobbers xmm3..xmm9) */
    .macro MKCQ roff, db
    vmovsd  \roff+0(%r12), %xmm3
    vmovsd  \roff+8(%r12), %xmm4
    vmovsd  \roff+16(%r12), %xmm5
    vmovsd  \roff+24(%r12), %xmm6
    vmovsd  %xmm3, \db+0(%rsp)
    vmulsd  %xmm3, %xmm4, %xmm7
    vmovsd  %xmm7, \db+8(%rsp)
    vmulsd  %xmm3, %xmm5, %xmm7
    vmovsd  %xmm7, \db+16(%rsp)
    vmulsd  %xmm3, %xmm6, %xmm7
    vmovsd  %xmm7, \db+24(%rsp)
    vmulsd  %xmm4, %xmm4, %xmm8
    vmulsd  %xmm5, %xmm5, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm6, %xmm6, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  .LChalf(%rip), %xmm3, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  \roff+48(%r12), %xmm9, %xmm9
    vmovsd  %xmm9, \db+32(%rsp)
    .endm

    .globl  ni_faceflux
    .type   ni_faceflux, @function
ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $600, %rsp

    vmovsd  %xmm0, 168(%rsp)            /* tiny      */
    vmovsd  %xmm1, 176(%rsp)            /* smalldens */
    vmovsd  %xmm2, 184(%rsp)            /* smallpres */
    vmovsd  %xmm3, 192(%rsp)            /* cvisc     */

    mov     %rdi, %r13                  /* n     */
    mov     %rdx, %r15                  /* shock */
    mov     %rcx, %rbp                  /* hybrid*/
    mov     %r8,  %r14                  /* flux  */
    lea     112(%rsi), %r12             /* &q[cell -1] */
    mov     $-1, %rbx                   /* c = -1 */

/* ======================= loop over cells c = -1 .. n ======================= */
.Lcell:
/* ---------------- step 1: flattening coefficient ---------------- */
    vmovsd  88(%r12), %xmm0             /* p[c+1] */
    vsubsd  -24(%r12), %xmm0, %xmm0     /* - p[c-1] */
    vandpd  .LCabs(%rip), %xmm0, %xmm0  /* d1 */
    vmovsd  144(%r12), %xmm1            /* p[c+2] */
    vsubsd  -80(%r12), %xmm1, %xmm1     /* - p[c-2] */
    vandpd  .LCabs(%rip), %xmm1, %xmm1  /* d2 */
    vmaxsd  .LCe99(%rip), %xmm1, %xmm1  /* max(d2,1e-99) */
    vdivsd  %xmm1, %xmm0, %xmm2         /* b */
    vmovsd  40(%r12), %xmm3             /* gamma[c] */
    vmulsd  32(%r12), %xmm3, %xmm3      /* gamma*p  */
    vdivsd  %xmm3, %xmm0, %xmm3         /* z */

    vmovsd  .LC085(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4         /* 0.85 - b */
    vdivsd  .LC010(%rip), %xmm4, %xmm4
    vminsd  .LCone(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4         /* a */

    vmovsd  .LCone(%rip), %xmm6         /* g = 1 */
    vmovsd  64(%r12), %xmm7             /* u[c+1] */
    vcomisd 8(%r12), %xmm7              /* u[c+1] ? u[c] */
    jae     .Lnog
    vmovsd  .LC075(%rip), %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6         /* 0.75 - z */
    vdivsd  .LChalf(%rip), %xmm6, %xmm6
    vminsd  .LCone(%rip), %xmm6, %xmm6
    vmaxsd  %xmm4, %xmm6, %xmm6
.Lnog:
    vminsd  .LCone(%rip), %xmm6, %xmm6
    vmovsd  %xmm6, 200(%rsp)            /* flat[c] */

/* ---------------- step 2: face states ---------------- */
    xor     %eax, %eax
.Lk:
    lea     (%r12,%rax,8), %rcx
    vmovsd  -112(%rcx), %xmm0           /* s0 */
    vmovsd  -56(%rcx), %xmm1            /* s1 */
    vmovsd  (%rcx), %xmm2               /* s2 */
    vmovsd  56(%rcx), %xmm3             /* s3 */
    vmovsd  112(%rcx), %xmm4            /* s4 */

    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vmulsd  .LC2(%rip), %xmm0, %xmm5
    vmulsd  .LC7(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LC11(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, 224(%rsp)
    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    vmulsd  .LC5(%rip), %xmm2, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vmulsd  .LC2(%rip), %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, 232(%rsp)
    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    vmulsd  .LC2(%rip), %xmm2, %xmm5
    vmulsd  .LC5(%rip), %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm4, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, 240(%rsp)
    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    vmulsd  .LC5(%rip), %xmm1, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  .LC2(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, 248(%rsp)
    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    vmulsd  .LC2(%rip), %xmm1, %xmm5
    vmulsd  .LC5(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, 256(%rsp)
    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    vmulsd  .LC11(%rip), %xmm2, %xmm5
    vmulsd  .LC7(%rip), %xmm3, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LC2(%rip), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC6(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, 264(%rsp)

    /* b1 */
    vmulsd  .LC2(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC13(%rip), %xmm5, %xmm5
    vmulsd  .LC4(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm7
    vmulsd  .LC3(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC025(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, 272(%rsp)
    /* b2 */
    vmulsd  .LC2(%rip), %xmm2, %xmm6
    vsubsd  %xmm6, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC13(%rip), %xmm5, %xmm5
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC025(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, 280(%rsp)
    /* b3 */
    vmulsd  .LC2(%rip), %xmm3, %xmm6
    vsubsd  %xmm6, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC13(%rip), %xmm5, %xmm5
    vmulsd  .LC3(%rip), %xmm2, %xmm7
    vmulsd  .LC4(%rip), %xmm3, %xmm6
    vsubsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC025(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, 288(%rsp)

    /* tau, c1..c3 */
    vmovsd  272(%rsp), %xmm5
    vsubsd  288(%rsp), %xmm5, %xmm5
    vandpd  .LCabs(%rip), %xmm5, %xmm5          /* tau */
    vmovsd  272(%rsp), %xmm6
    vaddsd  .LCe36(%rip), %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm6
    vaddsd  .LCone(%rip), %xmm6, %xmm13         /* c1 */
    vmovsd  280(%rsp), %xmm7
    vaddsd  .LCe36(%rip), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm5, %xmm7
    vaddsd  .LCone(%rip), %xmm7, %xmm14         /* c2 */
    vmovsd  288(%rsp), %xmm8
    vaddsd  .LCe36(%rip), %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm8
    vaddsd  .LCone(%rip), %xmm8, %xmm15         /* c3 */

    /* right value */
    vmulsd  .LC01(%rip), %xmm13, %xmm5
    vmulsd  .LC06(%rip), %xmm14, %xmm6
    vmulsd  .LC03(%rip), %xmm15, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5
    vdivsd  %xmm8, %xmm6, %xmm6
    vdivsd  %xmm8, %xmm7, %xmm7
    vmulsd  224(%rsp), %xmm5, %xmm5
    vmulsd  232(%rsp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  240(%rsp), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, 296(%rsp)

    /* left value */
    vmulsd  .LC03(%rip), %xmm13, %xmm5
    vmulsd  .LC06(%rip), %xmm14, %xmm6
    vmulsd  .LC01(%rip), %xmm15, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5
    vdivsd  %xmm8, %xmm6, %xmm6
    vdivsd  %xmm8, %xmm7, %xmm7
    vmulsd  248(%rsp), %xmm5, %xmm5
    vmulsd  256(%rsp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  264(%rsp), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm9                 /* l */

    vmovsd  296(%rsp), %xmm5                    /* r */

    /* flattening blend */
    vmovsd  200(%rsp), %xmm10                   /* flat */
    vmovsd  .LCone(%rip), %xmm11
    vsubsd  %xmm10, %xmm11, %xmm11              /* 1-flat */
    vmulsd  %xmm2, %xmm11, %xmm11               /* (1-flat)*s2 */
    vmulsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm11, %xmm9, %xmm9                /* l */
    vmulsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm11, %xmm5, %xmm5                /* r */

    /* monotonicity check */
    vsubsd  %xmm2, %xmm5, %xmm6                 /* r - s2 */
    vsubsd  %xmm9, %xmm2, %xmm7                 /* s2 - l */
    vmulsd  %xmm7, %xmm6, %xmm6
    vxorpd  %xmm8, %xmm8, %xmm8
    vcomisd %xmm8, %xmm6
    ja      .Lkeep
    vmovapd %xmm2, %xmm5
    vmovapd %xmm2, %xmm9
.Lkeep:
    vmovsd  %xmm9, 56(%rsp,%rax,8)              /* curL[k] */
    vmovsd  %xmm5, 112(%rsp,%rax,8)             /* curR[k] */
    inc     %rax
    cmp     $7, %rax
    jb      .Lk

    /* floors on rho and p */
    vmovsd  176(%rsp), %xmm0                    /* smalldens */
    vmovsd  184(%rsp), %xmm1                    /* smallpres */
    vmovsd  56(%rsp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 56(%rsp)
    vmovsd  112(%rsp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 112(%rsp)
    vmovsd  88(%rsp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 88(%rsp)
    vmovsd  144(%rsp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 144(%rsp)

    test    %rbx, %rbx
    js      .Lnext                              /* c == -1: no face yet */

/* ---------------- step 3: Riemann flux for face f = c ---------------- */
    vmovsd  0(%rsp), %xmm0
    vminsd  56(%rsp), %xmm0, %xmm0
    vminsd  32(%rsp), %xmm0, %xmm0
    vminsd  88(%rsp), %xmm0, %xmm0
    vcomisd 168(%rsp), %xmm0
    jb      .Lzero

    /* sound speeds and signal speeds */
    vmovsd  40(%rsp), %xmm0
    vmulsd  32(%rsp), %xmm0, %xmm0
    vdivsd  0(%rsp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0                 /* cL */
    vmovsd  96(%rsp), %xmm1
    vmulsd  88(%rsp), %xmm1, %xmm1
    vdivsd  56(%rsp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1                 /* cR */
    vmovsd  8(%rsp), %xmm2                      /* uL */
    vmovsd  64(%rsp), %xmm4                     /* uR */
    vsubsd  %xmm0, %xmm2, %xmm3
    vsubsd  %xmm1, %xmm4, %xmm5
    vminsd  %xmm5, %xmm3, %xmm6
    vmovsd  %xmm6, 504(%rsp)                    /* SL */
    vaddsd  %xmm0, %xmm2, %xmm3
    vaddsd  %xmm1, %xmm4, %xmm5
    vmaxsd  %xmm5, %xmm3, %xmm6
    vmovsd  %xmm6, 512(%rsp)                    /* SR */

    MKU     0, 304
    MKU     56, 344
    MKF     0, 304, 384
    MKF     56, 344, 424

    test    %rbp, %rbp
    jz      .Lhllc
    mov     (%r15,%rbx,8), %rax                 /* shock of cell f-1 */
    or      8(%r15,%rbx,8), %rax                /* shock of cell f   */
    jz      .Lhllc

    /* ---- hybrid HLL ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  504(%rsp), %xmm1
    vcomisd %xmm0, %xmm1
    ja      .LcopyFL                            /* SL > 0 */
    vmovsd  512(%rsp), %xmm2
    vcomisd %xmm0, %xmm2
    jb      .LcopyFR                            /* SR < 0 */
    vsubsd  %xmm1, %xmm2, %xmm3                 /* SR - SL */
    vmulsd  %xmm1, %xmm2, %xmm4                 /* SR*SL   */
    xor     %eax, %eax
.Lhll:
    vmovsd  384(%rsp,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5                 /* SR*FL */
    vmovsd  424(%rsp,%rax,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6                 /* SL*FR */
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  344(%rsp,%rax,8), %xmm6
    vsubsd  304(%rsp,%rax,8), %xmm6, %xmm6      /* UR-UL */
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, 464(%rsp,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jb      .Lhll
    jmp     .Lvisc

    /* ---- HLLC ---- */
.Lhllc:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  504(%rsp), %xmm1
    vcomisd %xmm0, %xmm1
    jae     .LcopyFL                            /* SL >= 0 */
    vmovsd  512(%rsp), %xmm2
    vcomisd %xmm0, %xmm2
    jb      .LcopyFR                            /* SR < 0 */

    vmovsd  0(%rsp), %xmm3                      /* rhoL */
    vmovsd  8(%rsp), %xmm4                      /* uL   */
    vsubsd  %xmm4, %xmm1, %xmm5
    vmulsd  %xmm5, %xmm3, %xmm5                 /* lm */
    vmovsd  56(%rsp), %xmm6                     /* rhoR */
    vmovsd  64(%rsp), %xmm7                     /* uR   */
    vsubsd  %xmm7, %xmm2, %xmm8
    vmulsd  %xmm8, %xmm6, %xmm8                 /* rm */

    vmulsd  %xmm7, %xmm8, %xmm9                 /* rm*uR */
    vmulsd  %xmm4, %xmm5, %xmm10                /* lm*uL */
    vsubsd  %xmm10, %xmm9, %xmm9
    vaddsd  32(%rsp), %xmm9, %xmm9              /* + pL */
    vsubsd  88(%rsp), %xmm9, %xmm9              /* - pR */
    vsubsd  %xmm5, %xmm8, %xmm10                /* rm - lm */
    vdivsd  %xmm10, %xmm9, %xmm11               /* qs */

    vsubsd  %xmm4, %xmm11, %xmm12
    vmulsd  %xmm5, %xmm12, %xmm12
    vaddsd  32(%rsp), %xmm12, %xmm12            /* ps */

    vcomisd %xmm0, %xmm11
    jb      .Lpickr
    xor     %ecx, %ecx                          /* state base = L */
    mov     $304, %r9d                          /* U base */
    mov     $384, %r10d                         /* F base */
    vmovapd %xmm1, %xmm10                       /* S = SL */
    jmp     .Lpicked
.Lpickr:
    mov     $56, %ecx
    mov     $344, %r9d
    mov     $424, %r10d
    vmovapd %xmm2, %xmm10                       /* S = SR */
.Lpicked:
    vmovsd  (%rsp,%rcx,1), %xmm3                /* rhoK */
    vmovsd  8(%rsp,%rcx,1), %xmm4               /* uK   */
    vsubsd  %xmm4, %xmm10, %xmm13               /* nk */
    vsubsd  %xmm11, %xmm10, %xmm14              /* dk */
    vmulsd  %xmm13, %xmm3, %xmm5
    vdivsd  %xmm14, %xmm5, %xmm5                /* rho*nk/dk */

    vmovsd  (%rsp,%r9,1), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vaddsd  (%rsp,%r10,1), %xmm7, %xmm7
    vmovsd  %xmm7, 464(%rsp)

    vmulsd  %xmm11, %xmm5, %xmm7
    vsubsd  8(%rsp,%r9,1), %xmm7, %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vaddsd  8(%rsp,%r10,1), %xmm7, %xmm7
    vmovsd  %xmm7, 472(%rsp)

    vmovsd  16(%rsp,%r9,1), %xmm6
    vmulsd  %xmm13, %xmm6, %xmm7
    vdivsd  %xmm14, %xmm7, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vaddsd  16(%rsp,%r10,1), %xmm7, %xmm7
    vmovsd  %xmm7, 480(%rsp)

    vmovsd  24(%rsp,%r9,1), %xmm6
    vmulsd  %xmm13, %xmm6, %xmm7
    vdivsd  %xmm14, %xmm7, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vaddsd  24(%rsp,%r10,1), %xmm7, %xmm7
    vmovsd  %xmm7, 488(%rsp)

    vmovsd  32(%rsp,%r9,1), %xmm6               /* U4 */
    vmulsd  %xmm13, %xmm6, %xmm7                /* U4*nk */
    vmulsd  %xmm11, %xmm12, %xmm8               /* ps*qs */
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  32(%rsp,%rcx,1), %xmm8              /* pK */
    vmulsd  %xmm4, %xmm8, %xmm8                 /* pK*uK */
    vsubsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm14, %xmm7, %xmm7                /* Us4 */
    vsubsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vaddsd  32(%rsp,%r10,1), %xmm7, %xmm7
    vmovsd  %xmm7, 496(%rsp)
    jmp     .Lvisc

.LcopyFL:
    vmovupd 384(%rsp), %ymm0
    vmovupd %ymm0, 464(%rsp)
    vmovsd  416(%rsp), %xmm1
    vmovsd  %xmm1, 496(%rsp)
    jmp     .Lvisc
.LcopyFR:
    vmovupd 424(%rsp), %ymm0
    vmovupd %ymm0, 464(%rsp)
    vmovsd  456(%rsp), %xmm1
    vmovsd  %xmm1, 496(%rsp)
    jmp     .Lvisc
.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, 464(%rsp)
    vmovupd %xmm0, 480(%rsp)
    vmovsd  %xmm0, 496(%rsp)

/* ---------------- step 4: artificial viscosity ---------------- */
.Lvisc:
    vmovsd  192(%rsp), %xmm0                    /* cvisc */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    je      .Lstore
    vmovsd  -48(%r12), %xmm2                    /* u of cell c-1 */
    vsubsd  8(%r12), %xmm2, %xmm2               /* uA - uB */
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0                 /* nu */
    MKCQ    -56, 304
    MKCQ    0, 344
    xor     %eax, %eax
.Lvl:
    vmovsd  304(%rsp,%rax,8), %xmm3
    vsubsd  344(%rsp,%rax,8), %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  464(%rsp,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, 464(%rsp,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jb      .Lvl

.Lstore:
    vmovupd 464(%rsp), %ymm0
    vmovupd %ymm0, (%r14)
    vmovsd  496(%rsp), %xmm1
    vmovsd  %xmm1, 32(%r14)
    add     $40, %r14

.Lnext:
    /* prevR <- curR */
    vmovupd 112(%rsp), %ymm0
    vmovupd %ymm0, 0(%rsp)
    vmovupd 144(%rsp), %xmm1
    vmovupd %xmm1, 32(%rsp)
    vmovsd  160(%rsp), %xmm2
    vmovsd  %xmm2, 48(%rsp)

    add     $56, %r12
    inc     %rbx
    cmp     %r13, %rbx
    jle     .Lcell

    vzeroupper
    add     $600, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   ni_faceflux, .-ni_faceflux

    .section .rodata
    .align  16
.LCabs: .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
    .align  8
.LCone: .double 1.0
.LChalf:.double 0.5
.LC2:   .double 2.0
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LC025: .double 0.25
.LC13:  .quad   0x3FF1555555555555      /* 13.0/12.0 */
.LCe36: .double 1e-36
.LCe99: .double 1e-99
.LC085: .double 0.85
.LC010: .double 0.10
.LC075: .double 0.75
.LC01:  .double 0.1
.LC03:  .double 0.3
.LC06:  .double 0.6
    .section .note.GNU-stack,"",@progbits
