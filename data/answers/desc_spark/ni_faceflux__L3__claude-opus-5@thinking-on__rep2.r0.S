/* ni_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
   void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
                    double tiny, double smalldens, double smallpres, double cvisc,
                    double *flux)
   x86-64 System V, AT&T syntax, SSE2/AVX only (no AVX-512, no calls).          */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux,@function

/* ---- stack frame layout (offsets from %rsp, fixed inside the function) ---- */
        .equ    PR,    0        /* prev cell right-face state, 7 doubles      */
        .equ    CLs,   64       /* current cell left-face state,  7 doubles   */
        .equ    CRs,   128      /* current cell right-face state, 7 doubles   */
        .equ    TINY,  192
        .equ    SMLD,  200
        .equ    SMLP,  208
        .equ    CVIS,  216
        .equ    HYB,   224
        .equ    ONEMC, 232      /* 1 - flattening coefficient                 */
        .equ    ULs,   240      /* conserved left,  5 doubles                 */
        .equ    URs,   288      /* conserved right, 5 doubles                 */
        .equ    FLs,   336      /* physical flux left,  5 doubles             */
        .equ    FRs,   384      /* physical flux right, 5 doubles             */
        .equ    FOUT,  432      /* resulting face flux, 5 doubles             */
        .equ    FRAME, 552

/* conserved vector + physical flux of a 7-double primitive state             */
.macro  CONSFLUX SRC, UU, FF
        vmovsd  \SRC+0(%rsp), %xmm0          /* rho   */
        vmovsd  \SRC+8(%rsp), %xmm1          /* u     */
        vmovsd  \SRC+16(%rsp), %xmm2         /* v     */
        vmovsd  \SRC+24(%rsp), %xmm3         /* w     */
        vmovsd  \SRC+32(%rsp), %xmm4         /* p     */
        vmovsd  \SRC+48(%rsp), %xmm6         /* eint  */
        vmovsd  %xmm0, \UU+0(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm7          /* rho u */
        vmovsd  %xmm7, \UU+8(%rsp)
        vmulsd  %xmm2, %xmm0, %xmm8          /* rho v */
        vmovsd  %xmm8, \UU+16(%rsp)
        vmulsd  %xmm3, %xmm0, %xmm9          /* rho w */
        vmovsd  %xmm9, \UU+24(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm10
        vmulsd  %xmm2, %xmm2, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm3, %xmm3, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10       /* u^2+v^2+w^2 */
        vmulsd  %xmm0, %xmm10, %xmm10
        vmulsd  Chalf(%rip), %xmm10, %xmm10
        vaddsd  %xmm6, %xmm10, %xmm10        /* E */
        vmovsd  %xmm10, \UU+32(%rsp)
        vmovsd  %xmm7, \FF+0(%rsp)           /* rho u */
        vmulsd  %xmm1, %xmm7, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5          /* rho u^2 + p */
        vmovsd  %xmm5, \FF+8(%rsp)
        vmulsd  %xmm1, %xmm8, %xmm5
        vmovsd  %xmm5, \FF+16(%rsp)
        vmulsd  %xmm1, %xmm9, %xmm5
        vmovsd  %xmm5, \FF+24(%rsp)
        vaddsd  %xmm4, %xmm10, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5          /* (E+p) u */
        vmovsd  %xmm5, \FF+32(%rsp)
.endm

ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp

        movq    %rdi, %r14                   /* n            */
        movq    %rdx, %r15                   /* shock        */
        movq    %rcx, HYB(%rsp)              /* hybrid       */
        vmovsd  %xmm0, TINY(%rsp)
        vmovsd  %xmm1, SMLD(%rsp)
        vmovsd  %xmm2, SMLP(%rsp)
        vmovsd  %xmm3, CVIS(%rsp)
        movq    %r8, %r13                    /* flux         */
        leaq    112(%rsi), %r12              /* &q[7*(c+3)] for c = -1 */
        movq    $-1, %rbx                    /* c            */

/* ====================== loop over cells c = -1 .. n ====================== */
.Lcell:
/* ---------------------------- 1. flattening ----------------------------- */
        vmovsd  88(%r12), %xmm0              /* p(c+1) */
        vsubsd  -24(%r12), %xmm0, %xmm0      /* - p(c-1) */
        vandpd  Cabs(%rip), %xmm0, %xmm0     /* d */
        vmovsd  144(%r12), %xmm1             /* p(c+2) */
        vsubsd  -80(%r12), %xmm1, %xmm1      /* - p(c-2) */
        vandpd  Cabs(%rip), %xmm1, %xmm1
        vmaxsd  Ceps99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2          /* b */
        vmovsd  40(%r12), %xmm3               /* gamma(c) */
        vmulsd  32(%r12), %xmm3, %xmm3        /* gamma*p  */
        vdivsd  %xmm3, %xmm0, %xmm3           /* z */
        vmovsd  Cone(%rip), %xmm15
        vmovsd  64(%r12), %xmm4               /* u(c+1) */
        vcomisd 8(%r12), %xmm4                /* u(c+1) vs u(c) */
        jae     .Lcoefdone
        vmovsd  C085(%rip), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5
        vdivsd  C01(%rip), %xmm5, %xmm5       /* (0.85-b)/0.10 */
        vxorpd  %xmm6, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  %xmm15, %xmm5, %xmm5          /* term1 in [0,1] */
        vmovsd  C075(%rip), %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vdivsd  Chalf(%rip), %xmm7, %xmm7     /* (0.75-z)/0.50 */
        vminsd  %xmm15, %xmm7, %xmm7          /* term2 capped at 1 */
        vmaxsd  %xmm7, %xmm5, %xmm5
        vminsd  %xmm15, %xmm5, %xmm15         /* coefficient */
.Lcoefdone:
        vmovsd  Cone(%rip), %xmm5
        vsubsd  %xmm15, %xmm5, %xmm5
        vmovsd  %xmm5, ONEMC(%rsp)

/* --------------------------- 2. reconstruction -------------------------- */
        xorl    %r11d, %r11d
.Lvar:
        leaq    (%r12,%r11,8), %rax           /* &s2 */
        vmovsd  -112(%rax), %xmm0             /* s0 */
        vmovsd  -56(%rax), %xmm1              /* s1 */
        vmovsd  (%rax), %xmm2                 /* s2 */
        vmovsd  56(%rax), %xmm3               /* s3 */
        vmovsd  112(%rax), %xmm4              /* s4 */
        /* b1 */
        vaddsd  %xmm1, %xmm1, %xmm5           /* 2 s1 */
        vsubsd  %xmm5, %xmm0, %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6           /* s0-2s1+s2 */
        vsubsd  %xmm5, %xmm6, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7           /* s0-4s1+3s2 */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  C1312(%rip), %xmm6, %xmm6
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  Cquart(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm8           /* b1 */
        /* b2 */
        vaddsd  %xmm2, %xmm2, %xmm5           /* 2 s2 */
        vsubsd  %xmm5, %xmm1, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6           /* s1-2s2+s3 */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  C1312(%rip), %xmm6, %xmm6
        vsubsd  %xmm3, %xmm1, %xmm7           /* s1-s3 */
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  Cquart(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm9           /* b2 */
        /* b3 */
        vaddsd  %xmm3, %xmm3, %xmm5           /* 2 s3 */
        vsubsd  %xmm5, %xmm2, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6           /* s2-2s3+s4 */
        vaddsd  %xmm2, %xmm6, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7
        vsubsd  %xmm5, %xmm7, %xmm7           /* 3s2-4s3+s4 */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  C1312(%rip), %xmm6, %xmm6
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  Cquart(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm10          /* b3 */
        /* tau and c1,c2,c3 */
        vsubsd  %xmm10, %xmm8, %xmm5
        vandpd  Cabs(%rip), %xmm5, %xmm5      /* tau */
        vaddsd  Ceps36(%rip), %xmm8, %xmm6
        vdivsd  %xmm6, %xmm5, %xmm6
        vaddsd  Cone(%rip), %xmm6, %xmm6      /* c1 */
        vaddsd  Ceps36(%rip), %xmm9, %xmm7
        vdivsd  %xmm7, %xmm5, %xmm7
        vaddsd  Cone(%rip), %xmm7, %xmm7      /* c2 */
        vaddsd  Ceps36(%rip), %xmm10, %xmm11
        vdivsd  %xmm11, %xmm5, %xmm11
        vaddsd  Cone(%rip), %xmm11, %xmm11    /* c3 */
        /* ---- right face value ---- */
        vmulsd  C01(%rip), %xmm6, %xmm8       /* a1 = 0.1 c1 */
        vmulsd  C06(%rip), %xmm7, %xmm9       /* a2 = 0.6 c2 */
        vmulsd  C03(%rip), %xmm11, %xmm10     /* a3 = 0.3 c3 */
        vmulsd  C2(%rip), %xmm0, %xmm12
        vmulsd  C7(%rip), %xmm1, %xmm13
        vsubsd  %xmm13, %xmm12, %xmm12
        vmulsd  C11(%rip), %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  C6(%rip), %xmm12, %xmm12      /* (2s0-7s1+11s2)/6 */
        vmulsd  %xmm8, %xmm12, %xmm12
        vmulsd  C5(%rip), %xmm2, %xmm13
        vsubsd  %xmm1, %xmm13, %xmm13
        vmulsd  C2(%rip), %xmm3, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vdivsd  C6(%rip), %xmm13, %xmm13      /* (-s1+5s2+2s3)/6 */
        vmulsd  %xmm9, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  C2(%rip), %xmm2, %xmm13
        vmulsd  C5(%rip), %xmm3, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm4, %xmm13, %xmm13
        vdivsd  C6(%rip), %xmm13, %xmm13      /* (2s2+5s3-s4)/6 */
        vmulsd  %xmm10, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm9, %xmm8, %xmm5
        vaddsd  %xmm10, %xmm5, %xmm5
        vdivsd  %xmm5, %xmm12, %xmm12         /* right (pre-flatten) */
        /* ---- left face value ---- */
        vmulsd  C03(%rip), %xmm6, %xmm8       /* 0.3 c1 */
        vmulsd  C06(%rip), %xmm7, %xmm9       /* 0.6 c2 */
        vmulsd  C01(%rip), %xmm11, %xmm10     /* 0.1 c3 */
        vmulsd  C5(%rip), %xmm1, %xmm13
        vsubsd  %xmm0, %xmm13, %xmm13
        vmulsd  C2(%rip), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vdivsd  C6(%rip), %xmm13, %xmm13      /* (-s0+5s1+2s2)/6 */
        vmulsd  %xmm8, %xmm13, %xmm13
        vmulsd  C2(%rip), %xmm1, %xmm14
        vmulsd  C5(%rip), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm14, %xmm14
        vsubsd  %xmm3, %xmm14, %xmm14
        vdivsd  C6(%rip), %xmm14, %xmm14      /* (2s1+5s2-s3)/6 */
        vmulsd  %xmm9, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  C11(%rip), %xmm2, %xmm14
        vmulsd  C7(%rip), %xmm3, %xmm5
        vsubsd  %xmm5, %xmm14, %xmm14
        vmulsd  C2(%rip), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm14, %xmm14
        vdivsd  C6(%rip), %xmm14, %xmm14      /* (11s2-7s3+2s4)/6 */
        vmulsd  %xmm10, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vaddsd  %xmm9, %xmm8, %xmm5
        vaddsd  %xmm10, %xmm5, %xmm5
        vdivsd  %xmm5, %xmm13, %xmm13         /* left (pre-flatten) */
        /* ---- flattening mix ---- */
        vmulsd  ONEMC(%rsp), %xmm2, %xmm5     /* (1-coef) s2 */
        vmulsd  %xmm15, %xmm12, %xmm12
        vaddsd  %xmm5, %xmm12, %xmm12
        vmulsd  %xmm15, %xmm13, %xmm13
        vaddsd  %xmm5, %xmm13, %xmm13
        /* ---- monotonicity check ---- */
        vsubsd  %xmm2, %xmm12, %xmm6          /* right - s2 */
        vsubsd  %xmm13, %xmm2, %xmm7          /* s2 - left  */
        vmulsd  %xmm7, %xmm6, %xmm6
        vxorpd  %xmm8, %xmm8, %xmm8
        vcomisd %xmm8, %xmm6
        ja      .Lkeep
        vmovapd %xmm2, %xmm12
        vmovapd %xmm2, %xmm13
.Lkeep:
        vmovsd  %xmm12, CRs(%rsp,%r11,8)
        vmovsd  %xmm13, CLs(%rsp,%r11,8)
        incq    %r11
        cmpq    $7, %r11
        jl      .Lvar

        /* floors on density and pressure of both face states */
        vmovsd  SMLD(%rsp), %xmm0
        vmaxsd  CLs+0(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, CLs+0(%rsp)
        vmaxsd  CRs+0(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, CRs+0(%rsp)
        vmovsd  SMLP(%rsp), %xmm0
        vmaxsd  CLs+32(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, CLs+32(%rsp)
        vmaxsd  CRs+32(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, CRs+32(%rsp)

        cmpq    $0, %rbx
        jl      .Lshift

/* ----------------------- 3. Riemann solver at face c -------------------- */
        vmovsd  PR+0(%rsp), %xmm0
        vminsd  CLs+0(%rsp), %xmm0, %xmm0
        vminsd  PR+32(%rsp), %xmm0, %xmm0
        vminsd  CLs+32(%rsp), %xmm0, %xmm0
        vcomisd TINY(%rsp), %xmm0
        jb      .Lzeroflux

        CONSFLUX PR, ULs, FLs
        CONSFLUX CLs, URs, FRs

        vmovsd  PR+40(%rsp), %xmm0
        vmulsd  PR+32(%rsp), %xmm0, %xmm0
        vdivsd  PR+0(%rsp), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0           /* aL */
        vmovsd  CLs+40(%rsp), %xmm1
        vmulsd  CLs+32(%rsp), %xmm1, %xmm1
        vdivsd  CLs+0(%rsp), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1           /* aR */
        vmovsd  PR+8(%rsp), %xmm2             /* uL */
        vmovsd  CLs+8(%rsp), %xmm3            /* uR */
        vsubsd  %xmm0, %xmm2, %xmm4
        vsubsd  %xmm1, %xmm3, %xmm5
        vminsd  %xmm5, %xmm4, %xmm6           /* SL */
        vaddsd  %xmm0, %xmm2, %xmm4
        vaddsd  %xmm1, %xmm3, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm7           /* SR */
        vxorpd  %xmm8, %xmm8, %xmm8

        cmpq    $0, HYB(%rsp)
        je      .Lhllc
        movq    (%r15,%rbx,8), %rax           /* shock[f]   (cell f-1) */
        orq     8(%r15,%rbx,8), %rax          /* shock[f+1] (cell f)   */
        jz      .Lhllc
/* ---- HLL ---- */
        vcomisd %xmm8, %xmm6
        ja      .LuseFL
        vcomisd %xmm8, %xmm7
        jb      .LuseFR
        vsubsd  %xmm6, %xmm7, %xmm9           /* SR-SL */
        vmulsd  %xmm6, %xmm7, %xmm10          /* SR*SL */
        xorl    %eax, %eax
.Lhllloop:
        vmovsd  FLs(%rsp,%rax,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  FRs(%rsp,%rax,8), %xmm1
        vmulsd  %xmm6, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  URs(%rsp,%rax,8), %xmm2
        vsubsd  ULs(%rsp,%rax,8), %xmm2, %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, FOUT(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lhllloop
        jmp     .Lvisc

/* ---- HLLC ---- */
.Lhllc:
        vcomisd %xmm8, %xmm6
        jae     .LuseFL
        vcomisd %xmm8, %xmm7
        jb      .LuseFR
        vmovsd  PR+8(%rsp), %xmm2             /* uL */
        vmovsd  CLs+8(%rsp), %xmm3            /* uR */
        vsubsd  %xmm2, %xmm6, %xmm0
        vmulsd  PR+0(%rsp), %xmm0, %xmm0      /* mL */
        vsubsd  %xmm3, %xmm7, %xmm1
        vmulsd  CLs+0(%rsp), %xmm1, %xmm1     /* mR */
        vmulsd  %xmm3, %xmm1, %xmm4
        vmulsd  %xmm2, %xmm0, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vaddsd  PR+32(%rsp), %xmm4, %xmm4
        vsubsd  CLs+32(%rsp), %xmm4, %xmm4
        vsubsd  %xmm0, %xmm1, %xmm5
        vdivsd  %xmm5, %xmm4, %xmm4           /* qs */
        vsubsd  %xmm2, %xmm4, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  PR+32(%rsp), %xmm5, %xmm5     /* ps */
        vcomisd %xmm8, %xmm4
        jb      .Lstarright
        leaq    PR(%rsp), %r9
        leaq    ULs(%rsp), %r10
        leaq    FLs(%rsp), %rdi
        vmovapd %xmm6, %xmm9                  /* S = SL */
        jmp     .Lstargo
.Lstarright:
        leaq    CLs(%rsp), %r9
        leaq    URs(%rsp), %r10
        leaq    FRs(%rsp), %rdi
        vmovapd %xmm7, %xmm9                  /* S = SR */
.Lstargo:
        vmovsd  8(%r9), %xmm2                 /* u */
        vsubsd  %xmm2, %xmm9, %xmm10v         /* placeholder */
.Lstarbody:
        vsubsd  %xmm2, %xmm9, %xmm10          /* k = S - u  */
        vsubsd  %xmm4, %xmm9, %xmm11          /* d = S - qs */
        vmovsd  0(%r9), %xmm0
        vmulsd  %xmm10, %xmm0, %xmm0
        vdivsd  %xmm11, %xmm0, %xmm0          /* rho* */
        vmovsd  0(%r10), %xmm12
        vsubsd  %xmm12, %xmm0, %xmm13
        vmulsd  %xmm9, %xmm13, %xmm13
        vaddsd  0(%rdi), %xmm13, %xmm13
        vmovsd  %xmm13, FOUT+0(%rsp)
        vmulsd  %xmm4, %xmm0, %xmm1
        vsubsd  8(%r10), %xmm1, %xmm13
        vmulsd  %xmm9, %xmm13, %xmm13
        vaddsd  8(%rdi), %xmm13, %xmm13
        vmovsd  %xmm13, FOUT+8(%rsp)
        vmulsd  16(%r9), %xmm0, %xmm1
        vsubsd  16(%r10), %xmm1, %xmm13
        vmulsd  %xmm9, %xmm13, %xmm13
        vaddsd  16(%rdi), %xmm13, %xmm13
        vmovsd  %xmm13, FOUT+16(%rsp)
        vmulsd  24(%r9), %xmm0, %xmm1
        vsubsd  24(%r10), %xmm1, %xmm13
        vmulsd  %xmm9, %xmm13, %xmm13
        vaddsd  24(%rdi), %xmm13, %xmm13
        vmovsd  %xmm13, FOUT+24(%rsp)
        vmovsd  32(%r10), %xmm12              /* E */
        vmulsd  %xmm10, %xmm12, %xmm1
        vmulsd  %xmm4, %xmm5, %xmm14          /* ps*qs */
        vaddsd  %xmm14, %xmm1, %xmm1
        vmovsd  32(%r9), %xmm14               /* p */
        vmulsd  %xmm2, %xmm14, %xmm14
        vsubsd  %xmm14, %xmm1, %xmm1
        vdivsd  %xmm11, %xmm1, %xmm1          /* E* */
        vsubsd  %xmm12, %xmm1, %xmm13
        vmulsd  %xmm9, %xmm13, %xmm13
        vaddsd  32(%rdi), %xmm13, %xmm13
        vmovsd  %xmm13, FOUT+32(%rsp)
        jmp     .Lvisc

.LuseFL:
        vmovupd FLs+0(%rsp), %xmm0
        vmovupd FLs+16(%rsp), %xmm1
        vmovsd  FLs+32(%rsp), %xmm2
        vmovupd %xmm0, FOUT+0(%rsp)
        vmovupd %xmm1, FOUT+16(%rsp)
        vmovsd  %xmm2, FOUT+32(%rsp)
        jmp     .Lvisc
.LuseFR:
        vmovupd FRs+0(%rsp), %xmm0
        vmovupd FRs+16(%rsp), %xmm1
        vmovsd  FRs+32(%rsp), %xmm2
        vmovupd %xmm0, FOUT+0(%rsp)
        vmovupd %xmm1, FOUT+16(%rsp)
        vmovsd  %xmm2, FOUT+32(%rsp)
        jmp     .Lvisc
.Lzeroflux:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovupd %xmm0, FOUT+0(%rsp)
        vmovupd %xmm0, FOUT+16(%rsp)
        vmovsd  %xmm0, FOUT+32(%rsp)

/* ---------------------------- 4. viscosity ------------------------------ */
.Lvisc:
        vmovsd  CVIS(%rsp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        je      .Lstore
        leaq    -56(%r12), %rax               /* cell f-1 */
        movq    %r12, %rcx                    /* cell f   */
        vmovsd  8(%rax), %xmm2                /* uA */
        vmovsd  8(%rcx), %xmm3                /* uB */
        vsubsd  %xmm3, %xmm2, %xmm4
        vmaxsd  %xmm1, %xmm4, %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4           /* nu */
        vmovsd  0(%rax), %xmm5                /* rhoA */
        vmovsd  0(%rcx), %xmm6                /* rhoB */
        vsubsd  %xmm6, %xmm5, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  FOUT+0(%rsp), %xmm7, %xmm7
        vmovsd  %xmm7, FOUT+0(%rsp)
        vmulsd  %xmm5, %xmm2, %xmm7
        vmulsd  %xmm6, %xmm3, %xmm8
        vsubsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  FOUT+8(%rsp), %xmm7, %xmm7
        vmovsd  %xmm7, FOUT+8(%rsp)
        vmovsd  16(%rax), %xmm9
        vmovsd  16(%rcx), %xmm10
        vmulsd  %xmm5, %xmm9, %xmm7
        vmulsd  %xmm6, %xmm10, %xmm8
        vsubsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  FOUT+16(%rsp), %xmm7, %xmm7
        vmovsd  %xmm7, FOUT+16(%rsp)
        vmovsd  24(%rax), %xmm11
        vmovsd  24(%rcx), %xmm12
        vmulsd  %xmm5, %xmm11, %xmm7
        vmulsd  %xmm6, %xmm12, %xmm8
        vsubsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  FOUT+24(%rsp), %xmm7, %xmm7
        vmovsd  %xmm7, FOUT+24(%rsp)
        vmulsd  %xmm2, %xmm2, %xmm7
        vmulsd  %xmm9, %xmm9, %xmm13
        vaddsd  %xmm13, %xmm7, %xmm7
        vmulsd  %xmm11, %xmm11, %xmm13
        vaddsd  %xmm13, %xmm7, %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7
        vmulsd  Chalf(%rip), %xmm7, %xmm7
        vaddsd  48(%rax), %xmm7, %xmm7        /* EA */
        vmulsd  %xmm3, %xmm3, %xmm8
        vmulsd  %xmm10, %xmm10, %xmm13
        vaddsd  %xmm13, %xmm8, %xmm8
        vmulsd  %xmm12, %xmm12, %xmm13
        vaddsd  %xmm13, %xmm8, %xmm8
        vmulsd  %xmm6, %xmm8, %xmm8
        vmulsd  Chalf(%rip), %xmm8, %xmm8
        vaddsd  48(%rcx), %xmm8, %xmm8        /* EB */
        vsubsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  FOUT+32(%rsp), %xmm7, %xmm7
        vmovsd  %xmm7, FOUT+32(%rsp)

.Lstore:
        leaq    (%rbx,%rbx,4), %rax
        shlq    $3, %rax
        addq    %r13, %rax
        vmovupd FOUT+0(%rsp), %xmm0
        vmovupd FOUT+16(%rsp), %xmm1
        vmovsd  FOUT+32(%rsp), %xmm2
        vmovupd %xmm0, (%rax)
        vmovupd %xmm1, 16(%rax)
        vmovsd  %xmm2, 32(%rax)

/* ------------------- shift current right state to previous -------------- */
.Lshift:
        vmovupd CRs+0(%rsp), %xmm0
        vmovupd CRs+16(%rsp), %xmm1
        vmovupd CRs+32(%rsp), %xmm2
        vmovsd  CRs+48(%rsp), %xmm3
        vmovupd %xmm0, PR+0(%rsp)
        vmovupd %xmm1, PR+16(%rsp)
        vmovupd %xmm2, PR+32(%rsp)
        vmovsd  %xmm3, PR+48(%rsp)

        incq    %rbx
        addq    $56, %r12
        cmpq    %r14, %rbx
        jle     .Lcell

        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

/* ------------------------------ constants ------------------------------- */
        .section .rodata
        .align  16
Cabs:   .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
Cone:   .quad   0x3ff0000000000000      /* 1.0      */
Chalf:  .quad   0x3fe0000000000000      /* 0.5      */
Cquart: .quad   0x3fd0000000000000      /* 0.25     */
C1312:  .quad   0x3ff1555555555555      /* 13/12    */
C085:   .quad   0x3feb333333333333      /* 0.85     */
C075:   .quad   0x3fe8000000000000      /* 0.75     */
C01:    .quad   0x3fb999999999999a      /* 0.1      */
C03:    .quad   0x3fd3333333333333      /* 0.3      */
C06:    .quad   0x3fe3333333333333      /* 0.6      */
C2:     .quad   0x4000000000000000      /* 2.0      */
C5:     .quad   0x4014000000000000      /* 5.0      */
C6:     .quad   0x4018000000000000      /* 6.0      */
C7:     .quad   0x401c000000000000      /* 7.0      */
C11:    .quad   0x4026000000000000      /* 11.0     */
Ceps36: .double 1e-36
Ceps99: .double 1e-99

        .section .note.GNU-stack,"",@progbits
