/* ===========================================================================
 *  spark_faceflux
 *
 *  void spark_faceflux(long n, const double *q, const long *shock,
 *                      long hybrid, double tiny, double smalldens,
 *                      double smallpres, double cvisc, double *flux);
 *
 *  x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *  Q[7*(i+4)+v] -> cell i, variable v;  v = 0..6:
 *      rho, u, v, w, p, gamma, e(volume)
 * =========================================================================== */

/* scratch frame (all below %rbp) */
        .equ    HYB_SLOT,  -48
        .equ    SLOT_SL,   -56
        .equ    SLOT_SR,   -64
        .equ    ULT,       -96     /* U_L[0..4]  : -96 .. -64 */
        .equ    FLT,      -136     /* F_L[0..4]  :-136 ..-104 */
        .equ    URT,      -176     /* U_R[0..4]  */
        .equ    FRT,      -216     /* F_R[0..4]  */

/* -------------------------------------------------------------------------
 *  UFLUX P UOFF FOFF
 *  conserved vector U[5] and physical flux F[5] of the face state at (%P)
 *  (7 doubles: rho,u,v,w,p,gamma,e).  U -> UOFF(%rbp), F -> FOFF(%rbp)
 * ------------------------------------------------------------------------- */
        .macro  UFLUX P UOFF FOFF
        vmovsd  (\P), %xmm0                 /* rho */
        vmovsd  %xmm0, \UOFF(%rbp)          /* U0 = rho */
        vmovsd  8(\P), %xmm1                /* u */
        vmulsd  %xmm1, %xmm0, %xmm2         /* rho u */
        vmovsd  %xmm2, \UOFF+8(%rbp)        /* U1 */
        vmovsd  16(\P), %xmm3               /* v */
        vmulsd  %xmm3, %xmm0, %xmm4         /* rho v */
        vmovsd  %xmm4, \UOFF+16(%rbp)       /* U2 */
        vmovsd  24(\P), %xmm5               /* w */
        vmulsd  %xmm5, %xmm0, %xmm6         /* rho w */
        vmovsd  %xmm6, \UOFF+24(%rbp)       /* U3 */
        vmovsd  48(\P), %xmm7               /* e   */
        vmulsd  %xmm1, %xmm1, %xmm8
        vmulsd  %xmm3, %xmm3, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  %xmm5, %xmm5, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8         /* u*u+v*v+w*w */
        vmulsd  %xmm8, %xmm0, %xmm8
        vmulsd  .Lc05(%rip), %xmm8, %xmm8
        vaddsd  %xmm7, %xmm8, %xmm8         /* E */
        vmovsd  %xmm8, \UOFF+32(%rbp)       /* U4 */
        vmovsd  %xmm2, \FOFF(%rbp)          /* F0 = rho u */
        vmulsd  %xmm1, %xmm2, %xmm9         /* rho u u */
        vaddsd  32(\P), %xmm9, %xmm9
        vmovsd  %xmm9, \FOFF+8(%rbp)        /* F1 */
        vmulsd  %xmm1, %xmm4, %xmm9
        vmovsd  %xmm9, \FOFF+16(%rbp)       /* F2 = rho u v */
        vmulsd  %xmm1, %xmm6, %xmm9
        vmovsd  %xmm9, \FOFF+24(%rbp)       /* F3 = rho u w */
        vaddsd  32(\P), %xmm8, %xmm9
        vmulsd  %xmm1, %xmm9, %xmm9
        vmovsd  %xmm9, \FOFF+32(%rbp)       /* F4 = (E+p) u */
        .endm

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $256, %rsp                  /* scratch area */

        movq    %rdi, %r10                  /* n */
        leaq    224(%rsi), %r11             /* qbase = q + 7*4 doubles */
        movq    %rdx, %r14                  /* shock */
        movq    %r8,  %r15                  /* flux  */
        movq    %rcx, HYB_SLOT(%rbp)        /* hybrid */
        vmovapd %xmm0, %xmm12               /* tiny */
        vmovapd %xmm1, %xmm13               /* smalldens */
        vmovapd %xmm2, %xmm14               /* smallpres */
        vmovapd %xmm3, %xmm15               /* cvisc */

        /* dynamic buffers:
             states : 120*(n+2) bytes  (coef + right[7] + left[7]) per cell
             val    :   8*(n+4) bytes  (flattening values for j=-2..n+1)      */
        leaq    2(%r10), %rax
        imulq   $120, %rax, %rbx            /* state buffer bytes */
        leaq    4(%r10), %rax
        salq    $3, %rax                    /* val bytes */
        addq    %rbx, %rax
        addq    $32, %rax
        andq    $-16, %rax
        subq    %rax, %rsp
        movq    %rsp, %r12                  /* state buffer base */
        leaq    (%r12,%rbx), %r13           /* val array base */

/* ========================================================================== *
 *  1. flattening:  val[j],  j = -2 .. n+1
 * ========================================================================== */
        movq    $-2, %rbx                   /* j */
.Lval:
        imulq   $56, %rbx, %rdi
        addq    %r11, %rdi                  /* & cell j */
        /* d = |p[j+1] - p[j-1]| */
        vmovsd  88(%rdi), %xmm0             /* p[j+1] */
        vsubsd  -24(%rdi), %xmm0, %xmm0     /* p[j-1] */
        vandpd  .Labs64(%rip), %xmm0, %xmm0
        /* |p[j+2] - p[j-2]| , at least 1e-99 */
        vmovsd  144(%rdi), %xmm1            /* p[j+2] */
        vsubsd  -80(%rdi), %xmm1, %xmm1     /* p[j-2] */
        vandpd  .Labs64(%rip), %xmm1, %xmm1
        vmaxsd  .Lc1e99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2         /* beta */
        /* z = d / (gamma[j] * p[j]) */
        vmovsd  40(%rdi), %xmm3             /* gamma */
        vmulsd  32(%rdi), %xmm3, %xmm3      /* gamma*p */
        vdivsd  %xmm3, %xmm0, %xmm4         /* z */
        /* t1 = clamp((0.85-beta)/(0.85-0.75) , 0 , 1) */
        vmovsd  .Lc085(%rip), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5         /* 0.85 - beta */
        vmovsd  .Lc085(%rip), %xmm6
        vsubsd  .Lc075(%rip), %xmm6, %xmm6  /* 0.85 - 0.75 */
        vdivsd  %xmm6, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  .Lc1(%rip), %xmm5, %xmm5
        /* t2 = min((0.75-z)/(0.75-0.25) , 1) */
        vmovsd  .Lc075(%rip), %xmm7
        vsubsd  %xmm4, %xmm7, %xmm7         /* 0.75 - z */
        vmovsd  .Lc075(%rip), %xmm6
        vsubsd  .Lc025(%rip), %xmm6, %xmm6  /* 0.75 - 0.25 */
        vdivsd  %xmm6, %xmm7, %xmm7
        vminsd  .Lc1(%rip), %xmm7, %xmm7
        vmaxsd  %xmm7, %xmm5, %xmm5         /* max(t1,t2) */
        /* if u[j+1] >= u[j-1] the value is 1 */
        vmovsd  64(%rdi), %xmm8             /* u[j+1] */
        vucomisd -48(%rdi), %xmm8           /* u[j-1] */
        jae     .Lval_one
        jmp     .Lval_store
.Lval_one:
        vmovsd  .Lc1(%rip), %xmm5
.Lval_store:
        leaq    2(%rbx), %rax               /* index j+2 */
        vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rbx
        leaq    1(%r10), %rcx               /* n+1 */
        cmpq    %rcx, %rbx
        jle     .Lval

/* ========================================================================== *
 *  2. reconstruction, cells c = -1 .. n   (index k = c+1)
 * ========================================================================== */
        xorq    %r8, %r8                    /* k = 0 */
        movq    %r12, %rbx                  /* state entry for cell c */
        movq    %r13, %r9                   /* & val[k] */
        leaq    -168(%r11), %rsi            /* & q cell (c-2) */
.Lcell:
        /* flattening coefficient = min(val[k],val[k+1],val[k+2]) */
        vmovsd  (%r9), %xmm5
        vminsd  8(%r9), %xmm5, %xmm5
        vminsd  16(%r9), %xmm5, %xmm5
        vmovsd  %xmm5, (%rbx)

        xorq    %rdi, %rdi                  /* v = 0..6 */
.Lvar:
        vmovsd  (%rsi,%rdi,8), %xmm0        /* s0 */
        vmovsd  56(%rsi,%rdi,8), %xmm1      /* s1 */
        vmovsd  112(%rsi,%rdi,8), %xmm2     /* s2 */
        vmovsd  168(%rsi,%rdi,8), %xmm3     /* s3 */
        vmovsd  224(%rsi,%rdi,8), %xmm4     /* s4 */

        /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
        vmovapd %xmm0, %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Lc1312(%rip), %xmm5, %xmm5
        vmovapd %xmm0, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6         /* s0-4s1 */
        vmovapd %xmm2, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7         /* 3s2 */
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lc025(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5         /* b1 */

        /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
        vmovapd %xmm1, %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lc1312(%rip), %xmm6, %xmm6
        vmovapd %xmm1, %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Lc025(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6         /* b2 */

        /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
        vmovapd %xmm2, %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Lc1312(%rip), %xmm7, %xmm7
        vmovapd %xmm2, %xmm8
        vaddsd  %xmm2, %xmm8, %xmm8
        vaddsd  %xmm2, %xmm8, %xmm8         /* 3s2 */
        vmovapd %xmm3, %xmm9
        vaddsd  %xmm3, %xmm9, %xmm9
        vaddsd  %xmm3, %xmm9, %xmm9
        vaddsd  %xmm3, %xmm9, %xmm9         /* 4s3 */
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8         /* 3s2-4s3+s4 */
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .Lc025(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7         /* b3 */

        /* tau = |b1 - b3| */
        vmovapd %xmm5, %xmm8
        vsubsd  %xmm7, %xmm8, %xmm8
        vandpd  .Labs64(%rip), %xmm8, %xmm8
        /* c1, c2, c3 = 1 + tau/(bk + 1e-36) */
        vmovapd %xmm5, %xmm9
        vaddsd  .Lc1e36(%rip), %xmm9, %xmm9
        vdivsd  %xmm9, %xmm8, %xmm9
        vaddsd  .Lc1(%rip), %xmm9, %xmm9
        vmovapd %xmm6, %xmm10
        vaddsd  .Lc1e36(%rip), %xmm10, %xmm10
        vdivsd  %xmm10, %xmm8, %xmm10
        vaddsd  .Lc1(%rip), %xmm10, %xmm10
        vmovapd %xmm7, %xmm11
        vaddsd  .Lc1e36(%rip), %xmm11, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm11
        vaddsd  .Lc1(%rip), %xmm11, %xmm11

        /* ---- right face value ---- */
        /* r1 = (2s0-7s1+11s2)/6 */
        vmovapd %xmm0, %xmm5
        vaddsd  %xmm0, %xmm5, %xmm5
        vmovsd  .Lc7(%rip), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmovsd  .Lc11(%rip), %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lc6(%rip), %xmm5, %xmm5
        /* r2 = (-s1+5s2+2s3)/6 */
        vmovsd  .Lc5(%rip), %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6
        vmovapd %xmm3, %xmm7
        vaddsd  %xmm3, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vdivsd  .Lc6(%rip), %xmm6, %xmm6
        /* r3 = (2s2+5s3-s4)/6 */
        vmovapd %xmm2, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7
        vmovsd  .Lc5(%rip), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vsubsd  %xmm4, %xmm7, %xmm7
        vdivsd  .Lc6(%rip), %xmm7, %xmm7
        /* weights .1 c1 , .6 c2 , .3 c3 */
        vmovsd  .Lc01(%rip), %xmm8
        vmulsd  %xmm9, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm5, %xmm5
        vmovsd  .Lc06(%rip), %xmm8
        vmulsd  %xmm10, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  .Lc03(%rip), %xmm8
        vmulsd  %xmm11, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5         /* numerator */
        vmovsd  .Lc01(%rip), %xmm6
        vmulsd  %xmm9, %xmm6, %xmm6
        vmovsd  .Lc06(%rip), %xmm7
        vmulsd  %xmm10, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  .Lc03(%rip), %xmm7
        vmulsd  %xmm11, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vdivsd  %xmm6, %xmm5, %xmm5         /* un-mixed right value */
        /* mix with cell value */
        vmovsd  (%rbx), %xmm6               /* coef */
        vmovsd  .Lc1(%rip), %xmm7
        vsubsd  %xmm6, %xmm7, %xmm7
        vmulsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%rbx,%rdi,8)       /* right face value */

        /* ---- left face value ---- */
        /* l1 = (-s0+5s1+2s2)/6 */
        vmovsd  .Lc5(%rip), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vsubsd  %xmm0, %xmm5, %xmm5
        vmovapd %xmm2, %xmm8
        vaddsd  %xmm2, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm5, %xmm5
        vdivsd  .Lc6(%rip), %xmm5, %xmm5
        /* l2 = (2s1+5s2-s3)/6 */
        vmovsd  .Lc5(%rip), %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        vmovapd %xmm1, %xmm8
        vaddsd  %xmm1, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm6, %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6
        vdivsd  .Lc6(%rip), %xmm6, %xmm6
        /* l3 = (11s2-7s3+2s4)/6 */
        vmovsd  .Lc11(%rip), %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7
        vmovsd  .Lc7(%rip), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vsubsd  %xmm8, %xmm7, %xmm7
        vmovapd %xmm4, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vdivsd  .Lc6(%rip), %xmm7, %xmm7
        /* weights .3 c1 , .6 c2 , .1 c3 */
        vmovsd  .Lc03(%rip), %xmm8
        vmulsd  %xmm9, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm5, %xmm5
        vmovsd  .Lc06(%rip), %xmm8
        vmulsd  %xmm10, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  .Lc01(%rip), %xmm8
        vmulsd  %xmm11, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        vmovsd  .Lc03(%rip), %xmm6
        vmulsd  %xmm9, %xmm6, %xmm6
        vmovsd  .Lc06(%rip), %xmm7
        vmulsd  %xmm10, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  .Lc01(%rip), %xmm7
        vmulsd  %xmm11, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vdivsd  %xmm6, %xmm5, %xmm5
        /* mix with cell value */
        vmovsd  (%rbx), %xmm6
        vmovsd  .Lc1(%rip), %xmm7
        vsubsd  %xmm6, %xmm7, %xmm7
        vmulsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        vmovsd  %xmm5, 64(%rbx,%rdi,8)      /* left face value */

        /* extremum check: (right-s2)*(s2-left) <= 0 -> both = s2 */
        vmovsd  8(%rbx,%rdi,8), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5
        vmovsd  64(%rbx,%rdi,8), %xmm6
        vsubsd  %xmm6, %xmm2, %xmm7
        vmulsd  %xmm7, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vucomisd %xmm6, %xmm5
        jbe     .Llim_reset
        jmp     .Llim_done
.Llim_reset:
        vmovsd  %xmm2, 8(%rbx,%rdi,8)
        vmovsd  %xmm2, 64(%rbx,%rdi,8)
.Llim_done:
        /* floor for density (v=0) and pressure (v=4) */
        cmpq    $0, %rdi
        jne     .Lchk_p
        vmovsd  8(%rbx,%rdi,8), %xmm5
        vmaxsd  %xmm13, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%rbx,%rdi,8)
        vmovsd  64(%rbx,%rdi,8), %xmm5
        vmaxsd  %xmm13, %xmm5, %xmm5
        vmovsd  %xmm5, 64(%rbx,%rdi,8)
        jmp     .Lvar_next
.Lchk_p:
        cmpq    $4, %rdi
        jne     .Lvar_next
        vmovsd  8(%rbx,%rdi,8), %xmm5
        vmaxsd  %xmm14, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%rbx,%rdi,8)
        vmovsd  64(%rbx,%rdi,8), %xmm5
        vmaxsd  %xmm14, %xmm5, %xmm5
        vmovsd  %xmm5, 64(%rbx,%rdi,8)
.Lvar_next:
        incq    %rdi
        cmpq    $7, %rdi
        jl      .Lvar

        /* next cell */
        addq    $120, %rbx
        addq    $8, %r9
        addq    $56, %rsi
        incq    %r8
        leaq    1(%r10), %rax
        cmpq    %rax, %r8
        jle     .Lcell

/* ========================================================================== *
 *  3. + 4. Riemann solver and viscosity, faces f = 0 .. n
 * ========================================================================== */
        xorq    %r8, %r8                    /* f = 0 */
        leaq    8(%r12), %rbx               /* left state  (right state of f-1) */
        leaq    184(%r12), %r12             /* right state (left face of f)  */
        subq    $56, %r11                   /* q cell f-1 */
        /* r14 = &shock[f], r15 = &flux[5f] */

.Lface:
        /* skip the Riemann solve when a density/pressure is below tiny */
        vmovsd  (%rbx), %xmm0
        vucomisd %xmm12, %xmm0
        jb      .Lflux_zero
        vmovsd  32(%rbx), %xmm0
        vucomisd %xmm12, %xmm0
        jb      .Lflux_zero
        vmovsd  (%r12), %xmm0
        vucomisd %xmm12, %xmm0
        jb      .Lflux_zero
        vmovsd  32(%r12), %xmm0
        vucomisd %xmm12, %xmm0
        jb      .Lflux_zero

        /* wave speed estimates */
        vmovsd  40(%rbx), %xmm0             /* gamma_L */
        vmulsd  32(%rbx), %xmm0, %xmm0
        vdivsd  (%rbx), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0         /* aL */
        vmovsd  40(%r12), %xmm1             /* gamma_R */
        vmulsd  32(%r12), %xmm1, %xmm1
        vdivsd  (%r12), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1         /* aR */
        vmovsd  8(%rbx), %xmm2
        vsubsd  %xmm0, %xmm2, %xmm2
        vmovsd  8(%r12), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vminsd  %xmm3, %xmm2, %xmm8         /* SL */
        vmovsd  8(%rbx), %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  8(%r12), %xmm3
        vaddsd  %xmm1, %xmm3, %xmm3
        vmaxsd  %xmm3, %xmm2, %xmm9         /* SR */
        vmovsd  %xmm8, SLOT_SL(%rbp)
        vmovsd  %xmm9, SLOT_SR(%rbp)

        /* conserved vectors and physical fluxes of both sides */
        UFLUX   %rbx, ULT, FLT
        UFLUX   %r12, URT, FRT

        /* hybrid / shock selection */
        cmpq    $0, HYB_SLOT(%rbp)
        je      .Lnonhy
        cmpq    $0, (%r14)                  /* shock[f]   (cell f-1) */
        jne     .Lhy
        cmpq    $0, 8(%r14)                 /* shock[f+1] (cell f)   */
        jne     .Lhy
        jmp     .Lnonhy

/* ---- hybrid: Davis / HLL ------------------------------------------------ */
.Lhy:
        xorq    %r9, %r9
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  SLOT_SL(%rbp), %xmm0
        vucomisd %xmm1, %xmm0               /* SL > 0 ? */
        ja      .Lout_FL
        vmovsd  SLOT_SR(%rbp), %xmm0
        vucomisd %xmm1, %xmm0               /* SR < 0 ? */
        jb      .Lout_FR
        /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
        vmovsd  SLOT_SL(%rbp), %xmm10
        vmovsd  SLOT_SR(%rbp), %xmm11
        vmulsd  %xmm10, %xmm11, %xmm7       /* SR*SL */
        xorq    %r9, %r9
.Lhll:
        vmovsd  FLT(%rbp,%r9,8), %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0        /* SR*FL */
        vmovsd  FRT(%rbp,%r9,8), %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2        /* SL*FR */
        vsubsd  %xmm2, %xmm0, %xmm0
        vmovsd  URT(%rbp,%r9,8), %xmm3
        vmovsd  ULT(%rbp,%r9,8), %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vsubsd  %xmm10, %xmm11, %xmm1       /* SR - SL */
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15,%r9,8)
        incq    %r9
        cmpq    $5, %r9
        jl      .Lhll
        jmp     .Lvisc

/* ---- non-hybrid: HLLC -------------------------------------------------- */
.Lnonhy:
        xorq    %r9, %r9
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  SLOT_SL(%rbp), %xmm0
        vucomisd %xmm1, %xmm0               /* SL >= 0 ? */
        jae     .Lout_FL

        /* tL = SL-uL , tR = SR-uR */
        vmovsd  8(%rbx), %xmm1              /* uL */
        vsubsd  %xmm1, %xmm0, %xmm0         /* tL */
        vmovsd  SLOT_SR(%rbp), %xmm2
        vmovsd  8(%r12), %xmm3              /* uR */
        vsubsd  %xmm3, %xmm2, %xmm2         /* tR */
        vmovsd  (%r12), %xmm4               /* rhoR */
        vmulsd  %xmm2, %xmm4, %xmm5         /* rhoR tR */
        vmovsd  (%rbx), %xmm6               /* rhoL */
        vmulsd  %xmm0, %xmm6, %xmm7         /* rhoL tL */
        vsubsd  %xmm7, %xmm5, %xmm8         /* den */
        vmulsd  %xmm3, %xmm5, %xmm5         /* rhoR uR tR */
        vmulsd  %xmm1, %xmm7, %xmm7         /* rhoL uL tL */
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  32(%rbx), %xmm5, %xmm5      /* + pL */
        vsubsd  32(%r12), %xmm5, %xmm5      /* - pR  -> num */
        vdivsd  %xmm8, %xmm5, %xmm9         /* qs */
        /* ps = rhoL tL (qs-uL) + pL */
        vsubsd  %xmm1, %xmm9, %xmm10        /* qs - uL */
        vmulsd  %xmm0, %xmm6, %xmm11        /* rhoL tL */
        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  32(%rbx), %xmm10, %xmm10    /* ps */

        vxorpd  %xmm11, %xmm11, %xmm11
        vucomisd %xmm11, %xmm9              /* qs >= 0 ? */
        jae     .Lstar_left
        vmovsd  SLOT_SR(%rbp), %xmm8
        vucomisd %xmm11, %xmm8              /* SR >= 0 ? */
        jae     .Lstar_right
        jmp     .Lout_FR

.Lstar_left:
        leaq    ULT(%rbp), %rdx
        movq    %rbx, %rax
        vmovsd  SLOT_SL(%rbp), %xmm8        /* S = SL */
        jmp     .Lstar
.Lstar_right:
        leaq    URT(%rbp), %rdx
        movq    %r12, %rax
        vmovsd  SLOT_SR(%rbp), %xmm8        /* S = SR */

.Lstar:
        /* %rax = chosen state, %rdx = chosen U block (F at %rdx-40) */
        vmovsd  8(%rax), %xmm0              /* u --------- */
        vsubsd  %xmm9, %xmm8, %xmm1         /* S - qs */
        vsubsd  %xmm0, %xmm8, %xmm2         /* S - u */
        vdivsd  %xmm1, %xmm2, %xmm3         /* r */
        vmovsd  (%rax), %xmm4               /* rho */
        vmulsd  %xmm3, %xmm4, %xmm5         /* star0 = rho r */
        vmulsd  %xmm9, %xmm5, %xmm6         /* star1 = rho r qs */
        vmulsd  16(%rdx), %xmm3, %xmm7      /* star2 = (rho v) r */
        /**/
        vmulsd  %xmm10, %xmm9, %xmm4        /* ps qs */
        vmulsd  32(%rax), %xmm0, %xmm2      /* p u */
        vsubsd  %xmm2, %xmm4, %xmm4
        vdivsd  %xmm1, %xmm4, %xmm2         /* /(S-qs) */
        vmulsd  32(%rdx), %xmm3, %xmm4      /* E r */
        vaddsd  %xmm2, %xmm4, %xmm2         /* star4 */
        /* flux = F + S*(star - U) */
        vsubsd  (%rdx), %xmm5, %xmm4
        vmulsd  %xmm8, %xmm4, %xmm4
        vaddsd  -40(%rdx), %xmm4, %xmm4
        vmovsd  %xmm4, (%r15)

        vsubsd  8(%rdx), %xmm6, %xmm4
        vmulsd  %xmm8, %xmm4, %xmm4
        vaddsd  -32(%rdx), %xmm4, %xmm4
        vmovsd  %xmm4, 8(%r15)

        vsubsd  16(%rdx), %xmm7, %xmm4
        vmulsd  %xmm8, %xmm4, %xmm4
        vaddsd  -24(%rdx), %xmm4, %xmm4
        vmovsd  %xmm4, 16(%r15)

        vmulsd  24(%rdx), %xmm3, %xmm5      /* star3 = (rho w) r */
        vsubsd  24(%rdx), %xmm5, %xmm4
        vmulsd  %xmm8, %xmm4, %xmm4
        vaddsd  -16(%rdx), %xmm4, %xmm4
        vmovsd  %xmm4, 24(%r15)

        vsubsd  32(%rdx), %xmm2, %xmm4
        vmulsd  %xmm8, %xmm4, %xmm4
        vaddsd  -8(%rdx), %xmm4, %xmm4
        vmovsd  %xmm4, 32(%r15)
        jmp     .Lvisc

/* ---- plain flux copies -------------------------------------------------- */
.Lout_FL:
        vmovsd  -136(%rbp), %xmm0
        vmovsd  %xmm0, (%r15)
        vmovsd  -128(%rbp), %xmm0
        vmovsd  %xmm0, 8(%r15)
        vmovsd  -120(%rbp), %xmm0
        vmovsd  %xmm0, 16(%r15)
        vmovsd  -112(%rbp), %xmm0
        vmovsd  %xmm0, 24(%r15)
        vmovsd  -104(%rbp), %xmm0
        vmovsd  %xmm0, 32(%r15)
        jmp     .Lvisc
.Lout_FR:
        vmovsd  -216(%rbp), %xmm0
        vmovsd  %xmm0, (%r15)
        vmovsd  -208(%rbp), %xmm0
        vmovsd  %xmm0, 8(%r15)
        vmovsd  -200(%rbp), %xmm0
        vmovsd  %xmm0, 16(%r15)
        vmovsd  -192(%rbp), %xmm0
        vmovsd  %xmm0, 24(%r15)
        vmovsd  -184(%rbp), %xmm0
        vmovsd  %xmm0, 32(%r15)
        jmp     .Lvisc

.Lflux_zero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15)
        vmovsd  %xmm0, 8(%r15)
        vmovsd  %xmm0, 16(%r15)
        vmovsd  %xmm0, 24(%r15)
        vmovsd  %xmm0, 32(%r15)

/* ========================================================================== *
 *  4. artificial viscosity  (added to every face)
 * ========================================================================== */
.Lvisc:
        UFLUX   %r11, ULT, FLT              /* U of cell f-1 */
        leaq    56(%r11), %rax
        UFLUX   %rax, URT, FRT              /* U of cell f   */
        vmovsd  8(%r11), %xmm0              /* uA */
        vsubsd  64(%r11), %xmm0, %xmm0      /* uA - uB */
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0        /* nu */
        xorq    %r9, %r9
.Lvisc_l:
        vmovsd  ULT(%rbp,%r9,8), %xmm1
        vsubsd  URT(%rbp,%r9,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r15,%r9,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r15,%r9,8)
        incq    %r9
        cmpq    $5, %r9
        jl      .Lvisc_l

        /* next face */
        addq    $120, %rbx
        addq    $120, %r12
        addq    $56, %r11
        addq    $8, %r14
        addq    $40, %r15
        incq    %r8
        cmpq    %r10, %r8
        jle     .Lface

/* ========================================================================= */
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

/* -------------------------------------------------------------------- */
        .section .rodata
        .align  16
.Labs64:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.Lc1:           .double 1.0
.Lc05:          .double 0.5
.Lc025:         .double 0.25
.Lc01:          .double 0.1
.Lc03:          .double 0.3
.Lc06:          .double 0.6
.Lc085:         .double 0.85
.Lc075:         .double 0.75
.Lc1312:        .double 1.08333333333333333333333333333333333333
.Lc5:           .double 5.0
.Lc6:           .double 6.0
.Lc7:           .double 7.0
.Lc11:          .double 11.0
.Lc1e36:        .double 1e-36
.Lc1e99:        .double 1e-99
