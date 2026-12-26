/*  ni_faceflux  --  x86-64 / System V, GNU as, AT&T syntax
 *
 *  void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 *  n      -> %rdi      tiny       -> %xmm0
 *  q      -> %rsi      smalldens  -> %xmm1
 *  shock  -> %rdx      smallpres  -> %xmm2
 *  hybrid -> %rcx      cvisc      -> %xmm3
 *  flux   -> %r8
 */

/* ---- stack frame offsets (relative to %rsp after the sub) ---- */
    .equ    LB,   0        /* left-face state of current cell  (7 doubles) */
    .equ    RB,   56       /* right-face state of current cell (7 doubles) */
    .equ    PB,   112      /* right-face state of previous cell (7 doubles)*/
    .equ    ULB,  168      /* conserved, left  state (5) */
    .equ    FLB,  208      /* flux,      left  state (5) */
    .equ    URB,  248      /* conserved, right state (5) */
    .equ    FRB,  288      /* flux,      right state (5) */
    .equ    TINY, 328
    .equ    SDEN, 336
    .equ    SPRE, 344
    .equ    CVIS, 352
    .equ    HYBR, 360
    .equ    FLAT, 368      /* flattening coefficient */
    .equ    OMC,  376      /* 1 - coefficient */
    .equ    ALS,  384      /* sound speed, left  */
    .equ    ARS,  392      /* sound speed, right */
    .equ    TMPR, 400      /* temporary (right reconstructed value) */

    .text

/* build conserved vector, physical flux and sound speed of one side.
 *  sb = offset of the 7 primitive variables
 *  uo = offset of conserved vector, fo = offset of flux, ao = offset of 'a'
 *  clobbers xmm0-xmm13
 */
    .macro  MKSTATE sb, uo, fo, ao
    vmovsd  \sb+0(%rsp), %xmm0          /* rho   */
    vmovsd  \sb+8(%rsp), %xmm1          /* u     */
    vmovsd  \sb+16(%rsp), %xmm2         /* v     */
    vmovsd  \sb+24(%rsp), %xmm3         /* w     */
    vmovsd  \sb+32(%rsp), %xmm4         /* p     */
    vmovsd  \sb+40(%rsp), %xmm5         /* gamma */
    vmovsd  \sb+48(%rsp), %xmm6         /* eint  */
    vmulsd  %xmm4, %xmm5, %xmm7
    vdivsd  %xmm0, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7
    vmovsd  %xmm7, \ao(%rsp)
    vmovsd  %xmm0, \uo+0(%rsp)
    vmulsd  %xmm1, %xmm0, %xmm8         /* rho*u */
    vmovsd  %xmm8, \uo+8(%rsp)
    vmulsd  %xmm2, %xmm0, %xmm9         /* rho*v */
    vmovsd  %xmm9, \uo+16(%rsp)
    vmulsd  %xmm3, %xmm0, %xmm10        /* rho*w */
    vmovsd  %xmm10, \uo+24(%rsp)
    vmulsd  %xmm1, %xmm1, %xmm11
    vmulsd  %xmm2, %xmm2, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm3, %xmm3, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11      /* u^2+v^2+w^2 */
    vmulsd  .Lhalf(%rip), %xmm0, %xmm12
    vmulsd  %xmm11, %xmm12, %xmm12
    vaddsd  %xmm6, %xmm12, %xmm12       /* E */
    vmovsd  %xmm12, \uo+32(%rsp)
    vmovsd  %xmm8, \fo+0(%rsp)
    vmulsd  %xmm1, %xmm8, %xmm13
    vaddsd  %xmm4, %xmm13, %xmm13
    vmovsd  %xmm13, \fo+8(%rsp)
    vmulsd  %xmm1, %xmm9, %xmm13
    vmovsd  %xmm13, \fo+16(%rsp)
    vmulsd  %xmm1, %xmm10, %xmm13
    vmovsd  %xmm13, \fo+24(%rsp)
    vaddsd  %xmm4, %xmm12, %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vmovsd  %xmm13, \fo+32(%rsp)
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
    sub     $520, %rsp

    vmovsd  %xmm0, TINY(%rsp)
    vmovsd  %xmm1, SDEN(%rsp)
    vmovsd  %xmm2, SPRE(%rsp)
    vmovsd  %xmm3, CVIS(%rsp)
    mov     %rcx, HYBR(%rsp)
    mov     %rdi, %r12                  /* n     */
    mov     %rsi, %r13                  /* q     */
    mov     %rdx, %r15                  /* shock */
    mov     %r8,  %r14                  /* flux  */

    mov     $-1, %rbx                   /* c = -1 */
    lea     112(%r13), %rbp             /* &q[cell c][0] */

/* =====================  loop over cells c = -1 .. n  ================== */
.Lcell:
/* ----------------------  step 1 : flattening  ------------------------- */
    vmovsd  88(%rbp), %xmm0             /* p(c+1) */
    vsubsd  -24(%rbp), %xmm0, %xmm0     /* - p(c-1) */
    vandpd  .Labs(%rip), %xmm0, %xmm0   /* d */
    vmovsd  144(%rbp), %xmm1            /* p(c+2) */
    vsubsd  -80(%rbp), %xmm1, %xmm1     /* - p(c-2) */
    vandpd  .Labs(%rip), %xmm1, %xmm1
    vmaxsd  .Ltiny99(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2         /* b */
    vmovsd  40(%rbp), %xmm3             /* gamma(c) */
    vmulsd  32(%rbp), %xmm3, %xmm3      /* gamma*p */
    vdivsd  %xmm3, %xmm0, %xmm3         /* z */
    vmovsd  64(%rbp), %xmm4             /* u(c+1) */
    vmovsd  8(%rbp), %xmm5              /* u(c)   */
    vcomisd %xmm5, %xmm4
    jae     .Lnoflat
    vmovsd  .Lp85(%rip), %xmm6
    vsubsd  %xmm2, %xmm6, %xmm6
    vdivsd  .Lp010(%rip), %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6
    vminsd  .Lone(%rip), %xmm6, %xmm6
    vmovsd  .Lp75(%rip), %xmm8
    vsubsd  %xmm3, %xmm8, %xmm8
    vdivsd  .Lp050(%rip), %xmm8, %xmm8
    vminsd  .Lone(%rip), %xmm8, %xmm8
    vmaxsd  %xmm8, %xmm6, %xmm6
    vminsd  .Lone(%rip), %xmm6, %xmm6
    jmp     .Lflatdone
.Lnoflat:
    vmovsd  .Lone(%rip), %xmm6
.Lflatdone:
    vmovsd  %xmm6, FLAT(%rsp)
    vmovsd  .Lone(%rip), %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, OMC(%rsp)

/* ---------------------  step 2 : reconstruction  ---------------------- */
    xor     %rcx, %rcx                  /* v = 0 */
.Lvar:
    lea     (%rbp,%rcx,8), %rax
    vmovsd  -112(%rax), %xmm0           /* s0 */
    vmovsd  -56(%rax), %xmm1            /* s1 */
    vmovsd  (%rax), %xmm2               /* s2 */
    vmovsd  56(%rax), %xmm3             /* s3 */
    vmovsd  112(%rax), %xmm4            /* s4 */

    /* b1 */
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6         /* s0-2s1+s2 */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lc1312(%rip), %xmm6, %xmm6
    vmulsd  .Lfour(%rip), %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm7
    vmulsd  .Lthree(%rip), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7         /* s0-4s1+3s2 */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .Lquart(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm8         /* b1 */
    /* b2 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lc1312(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .Lquart(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm9         /* b2 */
    /* b3 */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lc1312(%rip), %xmm6, %xmm6
    vmulsd  .Lthree(%rip), %xmm2, %xmm7
    vmulsd  .Lfour(%rip), %xmm3, %xmm5
    vsubsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .Lquart(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm10        /* b3 */
    /* tau */
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  .Labs(%rip), %xmm11, %xmm11 /* tau */
    /* c1,c2,c3 */
    vaddsd  .Leps36(%rip), %xmm8, %xmm8
    vdivsd  %xmm8, %xmm11, %xmm8
    vaddsd  .Lone(%rip), %xmm8, %xmm8   /* c1 */
    vaddsd  .Leps36(%rip), %xmm9, %xmm9
    vdivsd  %xmm9, %xmm11, %xmm9
    vaddsd  .Lone(%rip), %xmm9, %xmm9   /* c2 */
    vaddsd  .Leps36(%rip), %xmm10, %xmm10
    vdivsd  %xmm10, %xmm11, %xmm10
    vaddsd  .Lone(%rip), %xmm10, %xmm10 /* c3 */

    /* ---- right face value ---- */
    vaddsd  %xmm0, %xmm0, %xmm5
    vmulsd  .Lseven(%rip), %xmm1, %xmm11
    vsubsd  %xmm11, %xmm5, %xmm5
    vmulsd  .Leleven(%rip), %xmm2, %xmm11
    vaddsd  %xmm11, %xmm5, %xmm5
    vdivsd  .Lsix(%rip), %xmm5, %xmm5   /* p1 */
    vmulsd  .Lfive(%rip), %xmm2, %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm3, %xmm11
    vaddsd  %xmm11, %xmm6, %xmm6
    vdivsd  .Lsix(%rip), %xmm6, %xmm6   /* p2 */
    vaddsd  %xmm2, %xmm2, %xmm7
    vmulsd  .Lfive(%rip), %xmm3, %xmm11
    vaddsd  %xmm11, %xmm7, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7
    vdivsd  .Lsix(%rip), %xmm7, %xmm7   /* p3 */
    vmulsd  .Lp1c(%rip), %xmm8, %xmm11
    vmulsd  .Lp6c(%rip), %xmm9, %xmm12
    vmulsd  .Lp3c(%rip), %xmm10, %xmm13
    vaddsd  %xmm12, %xmm11, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmulsd  %xmm5, %xmm11, %xmm15
    vmulsd  %xmm6, %xmm12, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15
    vmulsd  %xmm7, %xmm13, %xmm7
    vaddsd  %xmm7, %xmm15, %xmm15
    vdivsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, TMPR(%rsp)

    /* ---- left face value ---- */
    vmulsd  .Lfive(%rip), %xmm1, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm2, %xmm11
    vaddsd  %xmm11, %xmm5, %xmm5
    vdivsd  .Lsix(%rip), %xmm5, %xmm5   /* m1 */
    vaddsd  %xmm1, %xmm1, %xmm6
    vmulsd  .Lfive(%rip), %xmm2, %xmm11
    vaddsd  %xmm11, %xmm6, %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vdivsd  .Lsix(%rip), %xmm6, %xmm6   /* m2 */
    vmulsd  .Leleven(%rip), %xmm2, %xmm7
    vmulsd  .Lseven(%rip), %xmm3, %xmm11
    vsubsd  %xmm11, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm4, %xmm11
    vaddsd  %xmm11, %xmm7, %xmm7
    vdivsd  .Lsix(%rip), %xmm7, %xmm7   /* m3 */
    vmulsd  .Lp3c(%rip), %xmm8, %xmm11
    vmulsd  .Lp6c(%rip), %xmm9, %xmm12
    vmulsd  .Lp1c(%rip), %xmm10, %xmm13
    vaddsd  %xmm12, %xmm11, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vmulsd  %xmm5, %xmm11, %xmm15
    vmulsd  %xmm6, %xmm12, %xmm6
    vaddsd  %xmm6, %xmm15, %xmm15
    vmulsd  %xmm7, %xmm13, %xmm7
    vaddsd  %xmm7, %xmm15, %xmm15
    vdivsd  %xmm14, %xmm15, %xmm15      /* left */

    /* ---- flattening mix ---- */
    vmovsd  TMPR(%rsp), %xmm6           /* right */
    vmovsd  FLAT(%rsp), %xmm5
    vmulsd  OMC(%rsp), %xmm2, %xmm7     /* (1-c)*s2 */
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm7, %xmm6, %xmm6         /* right */
    vmulsd  %xmm5, %xmm15, %xmm15
    vaddsd  %xmm7, %xmm15, %xmm15       /* left */
    /* ---- monotonicity ---- */
    vsubsd  %xmm2, %xmm6, %xmm8
    vsubsd  %xmm15, %xmm2, %xmm9
    vmulsd  %xmm9, %xmm8, %xmm8
    vxorpd  %xmm10, %xmm10, %xmm10
    vcomisd %xmm10, %xmm8
    ja      .Lkeep
    vmovapd %xmm2, %xmm6
    vmovapd %xmm2, %xmm15
.Lkeep:
    vmovsd  %xmm15, LB(%rsp,%rcx,8)
    vmovsd  %xmm6, RB(%rsp,%rcx,8)
    inc     %rcx
    cmp     $7, %rcx
    jb      .Lvar

    /* floors on density and pressure */
    vmovsd  LB+0(%rsp), %xmm0
    vmaxsd  SDEN(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, LB+0(%rsp)
    vmovsd  RB+0(%rsp), %xmm0
    vmaxsd  SDEN(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, RB+0(%rsp)
    vmovsd  LB+32(%rsp), %xmm0
    vmaxsd  SPRE(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, LB+32(%rsp)
    vmovsd  RB+32(%rsp), %xmm0
    vmaxsd  SPRE(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, RB+32(%rsp)

    test    %rbx, %rbx
    js      .Lnextcell                  /* c = -1 : no face yet */

/* ---------------------  step 3 : Riemann solver  ---------------------- */
    lea     (%rbx,%rbx,4), %rax
    lea     (%r14,%rax,8), %r9          /* &flux[5*f] */

    vmovsd  PB+0(%rsp), %xmm1
    vminsd  PB+32(%rsp), %xmm1, %xmm1
    vminsd  LB+0(%rsp), %xmm1, %xmm1
    vminsd  LB+32(%rsp), %xmm1, %xmm1
    vcomisd TINY(%rsp), %xmm1
    jb      .Lzeroflux

    MKSTATE PB, ULB, FLB, ALS
    MKSTATE LB, URB, FRB, ARS

    vmovsd  PB+8(%rsp), %xmm0           /* uL */
    vmovsd  ALS(%rsp), %xmm6            /* aL */
    vsubsd  %xmm6, %xmm0, %xmm1         /* uL-aL */
    vaddsd  %xmm6, %xmm0, %xmm4         /* uL+aL */
    vmovsd  LB+8(%rsp), %xmm2           /* uR */
    vmovsd  ARS(%rsp), %xmm7            /* aR */
    vsubsd  %xmm7, %xmm2, %xmm3         /* uR-aR */
    vaddsd  %xmm7, %xmm2, %xmm5         /* uR+aR */
    vminsd  %xmm3, %xmm1, %xmm1         /* SL */
    vmaxsd  %xmm5, %xmm4, %xmm4         /* SR */

    cmpq    $0, HYBR(%rsp)
    je      .Lhllc
    mov     (%r15,%rbx,8), %rax         /* shock[f]   (cell f-1) */
    or      8(%r15,%rbx,8), %rax        /* shock[f+1] (cell f)   */
    jz      .Lhllc

/* ------------------------------ HLL ---------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm1
    ja      .Lcopyfl                    /* SL > 0 */
    vcomisd %xmm0, %xmm4
    jb      .Lcopyfr                    /* SR < 0 */
    vsubsd  %xmm1, %xmm4, %xmm6         /* SR-SL */
    vmulsd  %xmm1, %xmm4, %xmm9         /* SR*SL */
    xor     %rcx, %rcx
.Lhllloop:
    vmovsd  FLB(%rsp,%rcx,8), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7         /* SR*FL */
    vmovsd  FRB(%rsp,%rcx,8), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8         /* SL*FR */
    vsubsd  %xmm8, %xmm7, %xmm7
    vmovsd  URB(%rsp,%rcx,8), %xmm8
    vsubsd  ULB(%rsp,%rcx,8), %xmm8, %xmm8
    vmulsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r9,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jb      .Lhllloop
    jmp     .Lvisc

.Lcopyfl:
    vmovupd FLB(%rsp), %ymm0
    vmovupd %ymm0, (%r9)
    vmovsd  FLB+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lvisc
.Lcopyfr:
    vmovupd FRB(%rsp), %ymm0
    vmovupd %ymm0, (%r9)
    vmovsd  FRB+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lvisc

/* ------------------------------ HLLC --------------------------------- */
.Lhllc:
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm1
    jae     .Lcopyfl                    /* SL >= 0 */
    vcomisd %xmm0, %xmm4
    jb      .Lcopyfr                    /* SR < 0 */

    vmovsd  PB+8(%rsp), %xmm2           /* uL */
    vmovsd  LB+8(%rsp), %xmm3           /* uR */
    vsubsd  %xmm2, %xmm1, %xmm5         /* SL-uL */
    vmulsd  PB+0(%rsp), %xmm5, %xmm5    /* mL = rhoL*(SL-uL) */
    vsubsd  %xmm3, %xmm4, %xmm6         /* SR-uR */
    vmulsd  LB+0(%rsp), %xmm6, %xmm6    /* mR = rhoR*(SR-uR) */
    vmulsd  %xmm3, %xmm6, %xmm7         /* mR*uR */
    vmulsd  %xmm2, %xmm5, %xmm8         /* mL*uL */
    vsubsd  %xmm8, %xmm7, %xmm7
    vaddsd  PB+32(%rsp), %xmm7, %xmm7   /* + pL */
    vsubsd  LB+32(%rsp), %xmm7, %xmm7   /* - pR */
    vsubsd  %xmm5, %xmm6, %xmm9         /* mR-mL */
    vdivsd  %xmm9, %xmm7, %xmm7         /* qs */
    vsubsd  %xmm2, %xmm7, %xmm10        /* qs-uL */
    vmulsd  %xmm5, %xmm10, %xmm10
    vaddsd  PB+32(%rsp), %xmm10, %xmm10 /* ps */

    vxorpd  %xmm11, %xmm11, %xmm11
    vcomisd %xmm11, %xmm7
    jb      .Lrsid
    vmovapd %xmm1, %xmm12               /* S = SL */
    mov     $PB, %eax
    mov     $ULB, %r10d
    mov     $FLB, %r11d
    jmp     .Lstar
.Lrsid:
    vmovapd %xmm4, %xmm12               /* S = SR */
    mov     $LB, %eax
    mov     $URB, %r10d
    mov     $FRB, %r11d
.Lstar:
    vmovsd  (%rsp,%rax), %xmm13         /* rho */
    vmovsd  8(%rsp,%rax), %xmm14        /* u   */
    vsubsd  %xmm14, %xmm12, %xmm15      /* k = S-u */
    vsubsd  %xmm7, %xmm12, %xmm11       /* d = S-qs */
    vmulsd  %xmm15, %xmm13, %xmm0
    vdivsd  %xmm11, %xmm0, %xmm0        /* star0 */
    vmulsd  %xmm7, %xmm0, %xmm1         /* star1 */
    vmovsd  16(%rsp,%rax), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vdivsd  %xmm11, %xmm2, %xmm2        /* star2 */
    vmovsd  24(%rsp,%rax), %xmm3
    vmulsd  %xmm13, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vdivsd  %xmm11, %xmm3, %xmm3        /* star3 */
    vmovsd  32(%rsp,%r10), %xmm4        /* E */
    vmulsd  %xmm15, %xmm4, %xmm4
    vmulsd  %xmm7, %xmm10, %xmm5        /* ps*qs */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  32(%rsp,%rax), %xmm5        /* p */
    vmulsd  %xmm14, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm11, %xmm4, %xmm4        /* star4 */

    vsubsd  (%rsp,%r10), %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  (%rsp,%r11), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    vsubsd  8(%rsp,%r10), %xmm1, %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  8(%rsp,%r11), %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r9)
    vsubsd  16(%rsp,%r10), %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  16(%rsp,%r11), %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r9)
    vsubsd  24(%rsp,%r10), %xmm3, %xmm3
    vmulsd  %xmm12, %xmm3, %xmm3
    vaddsd  24(%rsp,%r11), %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r9)
    vsubsd  32(%rsp,%r10), %xmm4, %xmm4
    vmulsd  %xmm12, %xmm4, %xmm4
    vaddsd  32(%rsp,%r11), %xmm4, %xmm4
    vmovsd  %xmm4, 32(%r9)
    jmp     .Lvisc

.Lzeroflux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, (%r9)
    vmovupd %xmm0, 16(%r9)
    vmovsd  %xmm0, 32(%r9)

/* ----------------------  step 4 : viscosity  -------------------------- */
.Lvisc:
    mov     CVIS(%rsp), %rax
    test    %rax, %rax
    jz      .Lnextcell
    vmovsd  -48(%rbp), %xmm0            /* uA */
    vmovsd  8(%rbp), %xmm1              /* uB */
    vsubsd  %xmm1, %xmm0, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vmaxsd  %xmm3, %xmm2, %xmm2
    vmulsd  CVIS(%rsp), %xmm2, %xmm2    /* nu */

    vmovsd  -56(%rbp), %xmm4            /* rhoA */
    vmovsd  -40(%rbp), %xmm5            /* vA   */
    vmovsd  -32(%rbp), %xmm6            /* wA   */
    vmulsd  %xmm0, %xmm0, %xmm7
    vmulsd  %xmm5, %xmm5, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm6, %xmm6, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vmulsd  .Lhalf(%rip), %xmm7, %xmm7
    vaddsd  -8(%rbp), %xmm7, %xmm7      /* EA */
    vmulsd  %xmm0, %xmm4, %xmm9
    vmulsd  %xmm5, %xmm4, %xmm10
    vmulsd  %xmm6, %xmm4, %xmm11

    vmovsd  (%rbp), %xmm12              /* rhoB */
    vmovsd  16(%rbp), %xmm13            /* vB   */
    vmovsd  24(%rbp), %xmm14            /* wB   */
    vmulsd  %xmm1, %xmm1, %xmm15
    vmulsd  %xmm13, %xmm13, %xmm3
    vaddsd  %xmm3, %xmm15, %xmm15
    vmulsd  %xmm14, %xmm14, %xmm3
    vaddsd  %xmm3, %xmm15, %xmm15
    vmulsd  %xmm12, %xmm15, %xmm15
    vmulsd  .Lhalf(%rip), %xmm15, %xmm15
    vaddsd  48(%rbp), %xmm15, %xmm15    /* EB */

    vsubsd  %xmm12, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r9), %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)
    vmulsd  %xmm1, %xmm12, %xmm3
    vsubsd  %xmm3, %xmm9, %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  8(%r9), %xmm9, %xmm9
    vmovsd  %xmm9, 8(%r9)
    vmulsd  %xmm13, %xmm12, %xmm3
    vsubsd  %xmm3, %xmm10, %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vaddsd  16(%r9), %xmm10, %xmm10
    vmovsd  %xmm10, 16(%r9)
    vmulsd  %xmm14, %xmm12, %xmm3
    vsubsd  %xmm3, %xmm11, %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  24(%r9), %xmm11, %xmm11
    vmovsd  %xmm11, 24(%r9)
    vsubsd  %xmm15, %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  32(%r9), %xmm7, %xmm7
    vmovsd  %xmm7, 32(%r9)

/* ---------------------------------------------------------------------- */
.Lnextcell:
    vmovupd RB+0(%rsp), %ymm0
    vmovupd %ymm0, PB+0(%rsp)
    vmovupd RB+32(%rsp), %xmm0
    vmovupd %xmm0, PB+32(%rsp)
    vmovsd  RB+48(%rsp), %xmm0
    vmovsd  %xmm0, PB+48(%rsp)

    add     $56, %rbp
    inc     %rbx
    cmp     %r12, %rbx
    jle     .Lcell

    vzeroupper
    add     $520, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   ni_faceflux, .-ni_faceflux

/* ---------------------------- constants ------------------------------- */
    .section .rodata
    .align  16
.Labs:      .quad   0x7fffffffffffffff
            .quad   0x7fffffffffffffff
    .align  8
.Lone:      .double 1.0
.Lhalf:     .double 0.5
.Lquart:    .double 0.25
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lfive:     .double 5.0
.Lsix:      .double 6.0
.Lseven:    .double 7.0
.Leleven:   .double 11.0
.Lc1312:    .double 1.08333333333333333333333333333333
.Lp1c:      .double 0.1
.Lp3c:      .double 0.3
.Lp6c:      .double 0.6
.Lp85:      .double 0.85
.Lp010:     .double 0.10
.Lp75:      .double 0.75
.Lp050:     .double 0.50
.Leps36:    .double 1e-36
.Ltiny99:   .double 1e-99
    .section .note.GNU-stack,"",@progbits
