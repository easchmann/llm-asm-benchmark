/* ===========================================================================
 *  spark_faceflux
 *
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux);
 *
 *  x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *
 *  Registers on entry:
 *      %rdi = n, %rsi = q, %rdx = shock, %rcx = hybrid,
 *      %xmm0 = tiny, %xmm1 = smalldens, %xmm2 = smallpres, %xmm3 = cvisc,
 *      %r8  = flux
 *
 *  q holds 7 doubles per cell in the order rho, u, v, w, p, gamma, e.
 *  Cell i lies at q + 56*(i+4) = qb + 56*i  with qb = q + 224.
 *  shock[i+1] is the flag of cell i.
 *  flux[5*f + v] is component v of the flux through face f.
 * =========================================================================== */

/* ---- fixed scratch frame (all below the saved registers) -------------- */
        .equ    SHYB,   -48             /* hybrid (long)                    */
        .equ    STINY,  -56             /* tiny (double)                    */
        .equ    SSL,    -64             /* SL                               */
        .equ    SSR,    -72             /* SR                               */
        .equ    SQS,    -80             /* contact speed qs                 */
        .equ    SPS,    -88             /* contact pressure ps              */
        .equ    SSS,    -96             /* chosen wave speed S              */
        .equ    SDEN1,  -104            /* 0.85 - 0.75                      */
        /* U_L[5] = UL+8i, F_L[5] = FL+8i with FL = UL-48, likewise R        */
        .equ    UL,     -160
        .equ    FL,     -208
        .equ    UR,     -256
        .equ    FR,     -304

/* -------------------------------------------------------------------------
 *  UFLUX P UB FB
 *  conserved vector -> UB(%rbp) and physical flux -> FB(%rbp) of the 7-value
 *  face state at address P (rho,u,v,w,p,gamma,e).  Blocks have 5 doubles,
 *  U[i] = UB+8i and F[i] = FB+8i  (FB = UB - 48).
 * ------------------------------------------------------------------------- */
        .macro  UFLUX  P  UB  FB
        vmovsd  0(\P), %xmm0            /* rho                              */
        vmovsd  8(\P), %xmm1            /* u                                */
        vmovsd  16(\P), %xmm2           /* v                                */
        vmovsd  24(\P), %xmm3           /* w                                */
        vmovsd  32(\P), %xmm4           /* p                                */
        vmovsd  48(\P), %xmm5           /* e (internal energy per volume)   */
        vmovsd  %xmm0, \UB(%rbp)        /* U0 = rho                         */
        vmulsd  %xmm1, %xmm0, %xmm6     /* rho u                            */
        vmovsd  %xmm6, \UB+8(%rbp)      /* U1                               */
        vmulsd  %xmm2, %xmm0, %xmm7     /* rho v                            */
        vmovsd  %xmm7, \UB+16(%rbp)     /* U2                               */
        vmulsd  %xmm3, %xmm0, %xmm8     /* rho w                            */
        vmovsd  %xmm8, \UB+24(%rbp)     /* U3                               */
        vmulsd  %xmm1, %xmm1, %xmm9     /* u^2                              */
        vmulsd  %xmm2, %xmm2, %xmm10    /* v^2                              */
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm3, %xmm3, %xmm10    /* w^2                              */
        vaddsd  %xmm10, %xmm9, %xmm9    /* u^2+v^2+w^2                      */
        vmulsd  %xmm0, %xmm9, %xmm9     /* rho*(..)                         */
        vmulsd  .Lq05(%rip), %xmm9, %xmm9
        vaddsd  %xmm5, %xmm9, %xmm9     /* E                                */
        vmovsd  %xmm9, \UB+32(%rbp)     /* U4                               */
        /* physical flux                                                    */
        vmovsd  %xmm6, \FB(%rbp)        /* F0 = rho u                       */
        vmulsd  %xmm1, %xmm6, %xmm10    /* rho u u                          */
        vaddsd  %xmm4, %xmm10, %xmm10   /*          + p                     */
        vmovsd  %xmm10, \FB+8(%rbp)     /* F1                               */
        vmulsd  %xmm1, %xmm7, %xmm10    /* rho u v                          */
        vmovsd  %xmm10, \FB+16(%rbp)    /* F2                               */
        vmulsd  %xmm1, %xmm8, %xmm10    /* rho u w                          */
        vmovsd  %xmm10, \FB+24(%rbp)    /* F3                               */
        vaddsd  %xmm4, %xmm9, %xmm10    /* E + p                            */
        vmulsd  %xmm1, %xmm10, %xmm10   /* (E+p) u                          */
        vmovsd  %xmm10, \FB+32(%rbp)    /* F4                               */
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
        subq    $320, %rsp

        movq    %rdi, %r15              /* n                                */
        leaq    224(%rsi), %r12         /* qb = q + 224                     */
        movq    %rdx, %r13              /* shock                            */
        movq    %r8,  %r14              /* flux                             */
        movq    %rcx, SHYB(%rbp)        /* hybrid                           */
        vmovsd  %xmm0, STINY(%rbp)      /* tiny                             */
        vmovsd  %xmm1, %xmm13           /* smalldens (kept for step 2)      */
        vmovsd  %xmm2, %xmm14           /* smallpres (kept for step 2)      */
        vmovsd  %xmm3, %xmm15           /* cvisc   (kept for step 4)        */

        /* SDEN1 = 0.85 - 0.75 evaluated with double arithmetic             */
        vmovsd  .Lq085(%rip), %xmm0
        vsubsd  .Lq075(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, SDEN1(%rbp)

        /* dynamic buffers: states 120*(n+2), val 8*(n+4)                   */
        leaq    2(%r15), %rax
        imulq   $120, %rax, %rbx        /* states bytes                     */
        leaq    4(%r15), %rax
        salq    $3, %rax                /* val bytes                        */
        addq    %rax, %rbx
        addq    $16, %rbx
        andq    $-16, %rbx
        subq    %rbx, %rsp              /* %rsp = states base               */

/* ==========================================================================
 *  1. flattening values val[j] for j = -2 .. n+1
 *     (val base = states base + 120*(n+2))
 * ========================================================================== */
        leaq    2(%r15), %rax
        imulq   $120, %rax, %r9
        addq    %rsp, %r9               /* val base                         */
        movq    $-2, %r10               /* j                                */
.Lval:
        imulq   $56, %r10, %rax
        addq    %r12, %rax              /* & cell j                         */
        /* d = |p[j+1] - p[j-1]|                                            */
        vmovsd  88(%rax), %xmm0         /* p[j+1]                           */
        vsubsd  -24(%rax), %xmm0, %xmm0 /* - p[j-1]                         */
        vandpd  .Labs(%rip), %xmm0, %xmm0
        /* divisor = max(|p[j+2] - p[j-2]|, 1e-99)                          */
        vmovsd  144(%rax), %xmm1        /* p[j+2]                           */
        vsubsd  -80(%rax), %xmm1, %xmm1 /* - p[j-2]                         */
        vandpd  .Labs(%rip), %xmm1, %xmm1
        vmaxsd  .Lq1e99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2     /* beta                             */
        /* z = d / (gamma[j] * p[j])                                        */
        vmovsd  40(%rax), %xmm3         /* gamma[j]                         */
        vmulsd  32(%rax), %xmm3, %xmm3  /* * p[j]                           */
        vdivsd  %xmm3, %xmm0, %xmm4     /* z                                */
        /* u[j+1] < u[j-1] ?                                                */
        vmovsd  64(%rax), %xmm5         /* u[j+1]                           */
        vmovsd  -48(%rax), %xmm6        /* u[j-1]                           */
        vucomisd %xmm6, %xmm5
        jae     .Lval_one
        /* t1 = clamp((0.85 - beta)/(0.85 - 0.75), 0, 1)                    */
        vmovsd  .Lq085(%rip), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5
        vdivsd  SDEN1(%rbp), %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  .Lq1(%rip), %xmm5, %xmm5
        /* t2 = min((0.75 - z)/(0.75 - 0.25), 1)                            */
        vmovsd  .Lq075(%rip), %xmm6
        vsubsd  %xmm4, %xmm6, %xmm6
        vdivsd  .Lq05(%rip), %xmm6, %xmm6
        vminsd  .Lq1(%rip), %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5     /* max(t1, t2)                      */
        jmp     .Lval_store
.Lval_one:
        vmovsd  .Lq1(%rip), %xmm5
.Lval_store:
        leaq    2(%r10), %rax
        vmovsd  %xmm5, (%r9,%rax,8)     /* val[j]                           */
        incq    %r10
        leaq    1(%r15), %rax
        cmpq    %rax, %r10
        jle     .Lval

/* ==========================================================================
 *  2. reconstruction for cells c = -1 .. n   (entry k = c+1)
 *     state entry: +0 coefficient, +8..+63 right[7], +64..+119 left[7]
 * ========================================================================== */
        xorq    %rbx, %rbx              /* k                                */
        movq    %rsp, %r11              /* state entry                      */
        leaq    2(%r15), %rdx
        imulq   $120, %rdx, %rdx
        addq    %rsp, %rdx              /* val pointer                      */
        leaq    -168(%r12), %r10        /* & cell (c-2)                     */
.Lcell:
        /* coefficient = min(val[c-1], val[c], val[c+1])                    */
        vmovsd  (%rdx), %xmm0
        vminsd  8(%rdx), %xmm0, %xmm0
        vminsd  16(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)

        xorq    %rdi, %rdi              /* v = 0..6                         */
.Lvar:
        vmovsd  0(%r10,%rdi,8), %xmm0    /* s0                              */
        vmovsd  56(%r10,%rdi,8), %xmm1   /* s1                              */
        vmovsd  112(%r10,%rdi,8), %xmm2  /* s2                              */
        vmovsd  168(%r10,%rdi,8), %xmm3  /* s3                              */
        vmovsd  224(%r10,%rdi,8), %xmm4  /* s4                              */

        /* b1                                                               */
        vmulsd  .Lq2(%rip), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Lq4(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  .Lq3(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lq1312(%rip), %xmm5, %xmm5
        vmulsd  .Lq025(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5      /* b1                             */
        /* b2                                                               */
        vmulsd  .Lq2(%rip), %xmm2, %xmm6
        vsubsd  %xmm6, %xmm1, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lq1312(%rip), %xmm6, %xmm6
        vsubsd  %xmm3, %xmm1, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Lq025(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6      /* b2                             */
        /* b3                                                               */
        vmulsd  .Lq2(%rip), %xmm3, %xmm7
        vsubsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Lq1312(%rip), %xmm7, %xmm7
        vmulsd  .Lq3(%rip), %xmm2, %xmm8
        vmulsd  .Lq4(%rip), %xmm3, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .Lq025(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7      /* b3                             */

        /* tau = |b1 - b3| , c_k = 1 + tau / (b_k + 1e-36)                  */
        vsubsd  %xmm7, %xmm5, %xmm8
        vandpd  .Labs(%rip), %xmm8, %xmm8 /* tau                            */
        vaddsd  .Lq1e36(%rip), %xmm5, %xmm9
        vdivsd  %xmm9, %xmm8, %xmm9
        vaddsd  .Lq1(%rip), %xmm9, %xmm9   /* c1                            */
        vaddsd  .Lq1e36(%rip), %xmm6, %xmm10
        vdivsd  %xmm10, %xmm8, %xmm10
        vaddsd  .Lq1(%rip), %xmm10, %xmm10 /* c2                            */
        vaddsd  .Lq1e36(%rip), %xmm7, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm11
        vaddsd  .Lq1(%rip), %xmm11, %xmm11 /* c3                            */

        /* ---------------- right face value -------------------------------- */
        /* r1 = (2 s0 - 7 s1 + 11 s2)/6                                     */
        vmulsd  .Lq2(%rip), %xmm0, %xmm5
        vmulsd  .Lq7(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  .Lq11(%rip), %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lq6(%rip), %xmm5, %xmm5
        /* r2 = (-s1 + 5 s2 + 2 s3)/6                                       */
        vmulsd  .Lq5(%rip), %xmm2, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6
        vmulsd  .Lq2(%rip), %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vdivsd  .Lq6(%rip), %xmm6, %xmm6
        /* r3 = (2 s2 + 5 s3 - s4)/6                                        */
        vmulsd  .Lq2(%rip), %xmm2, %xmm7
        vmulsd  .Lq5(%rip), %xmm3, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vsubsd  %xmm4, %xmm7, %xmm7
        vdivsd  .Lq6(%rip), %xmm7, %xmm7
        /* weights 0.1 c1, 0.6 c2, 0.3 c3                                   */
        vmulsd  .Lq01(%rip), %xmm9, %xmm8
        vmulsd  %xmm8, %xmm5, %xmm5
        vmulsd  .Lq06(%rip), %xmm10, %xmm8
        vmulsd  %xmm8, %xmm6, %xmm6
        vmulsd  .Lq03(%rip), %xmm11, %xmm8
        vmulsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm7, %xmm5, %xmm5       /* numerator                      */
        vmulsd  .Lq01(%rip), %xmm9, %xmm6
        vmulsd  .Lq06(%rip), %xmm10, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  .Lq03(%rip), %xmm11, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6       /* denominator                    */
        vdivsd  %xmm6, %xmm5, %xmm5
        /* mix with cell value                                              */
        vmovsd  (%r11), %xmm6              /* coefficient                    */
        vmovsd  .Lq1(%rip), %xmm7
        vsubsd  %xmm6, %xmm7, %xmm7        /* 1 - coefficient                */
        vmulsd  %xmm6, %xmm5, %xmm5        /* coefficient * value            */
        vmulsd  %xmm7, %xmm2, %xmm7        /* (1 - coefficient) * s2         */
        vaddsd  %xmm7, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r11,%rdi,8)      /* right face value               */

        /* ---------------- left face value --------------------------------- */
        /* l1 = (-s0 + 5 s1 + 2 s2)/6                                       */
        vmulsd  .Lq5(%rip), %xmm1, %xmm5
        vsubsd  %xmm0, %xmm5, %xmm5
        vmulsd  .Lq2(%rip), %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lq6(%rip), %xmm5, %xmm5
        /* l2 = (2 s1 + 5 s2 - s3)/6                                        */
        vmulsd  .Lq2(%rip), %xmm1, %xmm6
        vmulsd  .Lq5(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6
        vdivsd  .Lq6(%rip), %xmm6, %xmm6
        /* l3 = (11 s2 - 7 s3 + 2 s4)/6                                     */
        vmulsd  .Lq11(%rip), %xmm2, %xmm7
        vmulsd  .Lq7(%rip), %xmm3, %xmm8
        vsubsd  %xmm8, %xmm7, %xmm7
        vmulsd  .Lq2(%rip), %xmm4, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vdivsd  .Lq6(%rip), %xmm7, %xmm7
        /* weights 0.3 c1, 0.6 c2, 0.1 c3                                   */
        vmulsd  .Lq03(%rip), %xmm9, %xmm8
        vmulsd  %xmm8, %xmm5, %xmm5
        vmulsd  .Lq06(%rip), %xmm10, %xmm8
        vmulsd  %xmm8, %xmm6, %xmm6
        vmulsd  .Lq01(%rip), %xmm11, %xmm8
        vmulsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm7, %xmm5, %xmm5
        vmulsd  .Lq03(%rip), %xmm9, %xmm6
        vmulsd  .Lq06(%rip), %xmm10, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  .Lq01(%rip), %xmm11, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vdivsd  %xmm6, %xmm5, %xmm5
        /* mix with cell value                                              */
        vmovsd  (%r11), %xmm6
        vmovsd  .Lq1(%rip), %xmm7
        vsubsd  %xmm6, %xmm7, %xmm7
        vmulsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        vmovsd  %xmm5, 64(%r11,%rdi,8)     /* left face value                */

        /* extremum test: (right - s2)*(s2 - left) > 0 ?                    */
        vmovsd  8(%r11,%rdi,8), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5        /* right - s2                     */
        vmovsd  64(%r11,%rdi,8), %xmm6
        vsubsd  %xmm6, %xmm2, %xmm7        /* s2 - left                      */
        vmulsd  %xmm7, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vucomisd %xmm6, %xmm5
        jbe     .Llim_reset
        jmp     .Llim_done
.Llim_reset:
        vmovsd  %xmm2, 8(%r11,%rdi,8)
        vmovsd  %xmm2, 64(%r11,%rdi,8)
.Llim_done:
        /* density / pressure floors                                        */
        cmpq    $0, %rdi
        je      .Lfloor_rho
        cmpq    $4, %rdi
        je      .Lfloor_p
        jmp     .Lvar_next
.Lfloor_rho:
        vmovsd  8(%r11,%rdi,8), %xmm5
        vmaxsd  %xmm13, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r11,%rdi,8)
        vmovsd  64(%r11,%rdi,8), %xmm5
        vmaxsd  %xmm13, %xmm5, %xmm5
        vmovsd  %xmm5, 64(%r11,%rdi,8)
        jmp     .Lvar_next
.Lfloor_p:
        vmovsd  8(%r11,%rdi,8), %xmm5
        vmaxsd  %xmm14, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r11,%rdi,8)
        vmovsd  64(%r11,%rdi,8), %xmm5
        vmaxsd  %xmm14, %xmm5, %xmm5
        vmovsd  %xmm5, 64(%r11,%rdi,8)
.Lvar_next:
        incq    %rdi
        cmpq    $7, %rdi
        jl      .Lvar

        addq    $120, %r11                  /* next entry                   */
        addq    $8, %rdx                    /* next val                     */
        addq    $56, %r10                   /* next base cell               */
        incq    %rbx
        leaq    1(%r15), %rax
        cmpq    %rax, %rbx
        jle     .Lcell

/* ==========================================================================
 *  3. + 4.   faces f = 0 .. n
 *     left state  = right face of cell f-1 = entry(f) + 8
 *     right state = left face of cell f   = entry(f+1) + 64
 * ========================================================================== */
        xorq    %rbx, %rbx                  /* f                            */
        movq    %rsp, %r10
        addq    $8, %r10                    /* left state                   */
        movq    %rsp, %r11
        addq    $184, %r11                  /* right state                  */
        leaq    -56(%r12), %rsi             /* q cell f-1                   */

.Lface:
        /* tiny test on the two densities and the two pressures             */
        vmovsd  (%r10), %xmm0
        vucomisd STINY(%rbp), %xmm0
        jb      .Lflux_zero
        vmovsd  32(%r10), %xmm0
        vucomisd STINY(%rbp), %xmm0
        jb      .Lflux_zero
        vmovsd  (%r11), %xmm0
        vucomisd STINY(%rbp), %xmm0
        jb      .Lflux_zero
        vmovsd  32(%r11), %xmm0
        vucomisd STINY(%rbp), %xmm0
        jb      .Lflux_zero

        /* sound speeds                                                     */
        vmovsd  40(%r10), %xmm0
        vmulsd  32(%r10), %xmm0, %xmm0
        vdivsd  (%r10), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0         /* aL                           */
        vmovsd  40(%r11), %xmm1
        vmulsd  32(%r11), %xmm1, %xmm1
        vdivsd  (%r11), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1         /* aR                           */
        vmovsd  8(%r10), %xmm2              /* uL                           */
        vmovsd  8(%r11), %xmm3              /* uR                           */
        vsubsd  %xmm0, %xmm2, %xmm4
        vsubsd  %xmm1, %xmm3, %xmm5
        vminsd  %xmm5, %xmm4, %xmm6         /* SL                           */
        vmovsd  %xmm6, SSL(%rbp)
        vaddsd  %xmm0, %xmm2, %xmm4
        vaddsd  %xmm1, %xmm3, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm6         /* SR                           */
        vmovsd  %xmm6, SSR(%rbp)

        /* conserved vectors and physical fluxes of both sides              */
        UFLUX   %r10, UL, FL
        UFLUX   %r11, UR, FR

        /* selection of the Riemann solver                                  */
        cmpq    $0, SHYB(%rbp)
        je      .Lnonhy
        cmpq    $0, 0(%r13)                 /* shock[f]   : cell f-1        */
        jne     .Lhy
        cmpq    $0, 8(%r13)                 /* shock[f+1] : cell f          */
        jne     .Lhy

/* ---- non-hybrid: HLLC -------------------------------------------------- */
.Lnonhy:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  SSL(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* SL >= 0 ?                    */
        jae     .LoutFL

        vmovsd  8(%r10), %xmm2              /* uL                           */
        vmovsd  8(%r11), %xmm3              /* uR                           */
        vmovsd  SR(%rbp), %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4         /* tR = SR - uR                 */
        vmovsd  SL(%rbp), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5         /* tL = SL - uL                 */

        vmovsd  0(%r11), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6         /* rhoR uR                      */
        vmulsd  %xmm4, %xmm6, %xmm6         /* rhoR uR tR                   */
        vmovsd  0(%r10), %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7         /* rhoL uL                      */
        vmulsd  %xmm5, %xmm7, %xmm7         /* rhoL uL tL                   */
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  32(%r10), %xmm6, %xmm6      /* + pL                         */
        vsubsd  32(%r11), %xmm6, %xmm6      /* - pR                         */  /* num */

        vmovsd  0(%r11), %xmm8
        vmulsd  %xmm4, %xmm8, %xmm8         /* rhoR tR                      */
        vmovsd  0(%r10), %xmm9
        vmulsd  %xmm5, %xmm9, %xmm9         /* rhoL tL                      */
        vsubsd  %xmm9, %xmm8, %xmm8         /* den                          */
        vdivsd  %xmm8, %xmm6, %xmm6         /* qs                           */
        vmovsd  %xmm6, SQS(%rbp)

        vsubsd  %xmm2, %xmm6, %xmm7         /* qs - uL                      */
        vmulsd  %xmm7, %xmm9, %xmm7         /* rhoL tL (qs - uL)            */
        vaddsd  32(%r10), %xmm7, %xmm7      /* ps                           */
        vmovsd  %xmm7, SPS(%rbp)

        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  SQS(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* qs >= 0 ?                    */
        jae     .LstarL
        vmovsd  SSR(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* SR >= 0 ?                    */
        jae     .LstarR
        jmp     .LoutFR

.LstarL:
        vmovsd  SSL(%rbp), %xmm8
        vmovsd  %xmm8, SSS(%rbp)
        movq    %r10, %rax
        leaq    UL(%rbp), %rdx
        jmp     .Lstar
.LstarR:
        vmovsd  SSR(%rbp), %xmm8
        vmovsd  %xmm8, SSS(%rbp)
        movq    %r11, %rax
        leaq    UR(%rbp), %rdx

        /* %rax = chosen state, %rdx = chosen U block (F at %rdx - 48)      */
.Lstar:
        vmovsd  SQS(%rbp), %xmm6            /* qs                           */
        vmovsd  SSS(%rbp), %xmm8            /* S                            */
        vmovsd  8(%rax), %xmm0              /* u                            */
        vsubsd  %xmm6, %xmm8, %xmm1         /* S - qs                       */
        vsubsd  %xmm0, %xmm8, %xmm2         /* S - u                        */
        vdivsd  %xmm1, %xmm2, %xmm3         /* r                            */
        vmovsd  (%rax), %xmm4               /* rho                          */
        vmulsd  %xmm3, %xmm4, %xmm5         /* star0 = rho r                */
        vmulsd  %xmm6, %xmm5, %xmm7         /* star1 = rho r qs             */
        vmulsd  16(%rdx), %xmm3, %xmm9      /* star2 = (rho v) r            */
        vmulsd  24(%rdx), %xmm3, %xmm10     /* star3 = (rho w) r            */
        vmulsd  32(%rax), %xmm0, %xmm0      /* p u                          */
        vmulsd  SPS(%rbp), %xmm6, %xmm6     /* ps qs                        */
        vsubsd  %xmm0, %xmm6, %xmm6
        vdivsd  %xmm1, %xmm6, %xmm6         /* (ps qs - p u)/(S - qs)       */
        vmulsd  32(%rdx), %xmm3, %xmm11     /* E r                          */
        vaddsd  %xmm6, %xmm11, %xmm11       /* star4                        */

        vmovsd  -48(%rdx), %xmm1
        vsubsd  0(%rdx), %xmm5, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 0(%r14)

        vmovsd  -40(%rdx), %xmm1
        vsubsd  8(%rdx), %xmm7, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 8(%r14)

        vmovsd  -32(%rdx), %xmm1
        vsubsd  16(%rdx), %xmm9, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 16(%r14)

        vmovsd  -24(%rdx), %xmm1
        vsubsd  24(%rdx), %xmm10, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 24(%r14)

        vmovsd  -16(%rdx), %xmm1
        vsubsd  32(%rdx), %xmm11, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 32(%r14)
        jmp     .Lvisc

/* ---- hybrid: Davis wave speeds with HLL flux -------------------------- */
.Lhy:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  SSL(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* SL > 0 ?                     */
        ja      .LoutFL
        vmovsd  SSR(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* SR < 0 ?                     */
        jb      .LoutFR

        vmovsd  SSL(%rbp), %xmm10           /* SL                           */
        vmovsd  SSR(%rbp), %xmm11           /* SR                           */
        vsubsd  %xmm10, %xmm11, %xmm6       /* SR - SL                      */
        vmulsd  %xmm10, %xmm11, %xmm7       /* SL * SR                      */
        leaq    FL(%rbp), %rdi
        leaq    FR(%rbp), %rcx
        leaq    UL(%rbp), %r8
        leaq    UR(%rbp), %r9
        xorq    %rax, %rax
.Lhll:
        vmovsd  0(%rdi,%rax,8), %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0        /* SR * FL                      */
        vmovsd  0(%rcx,%rax,8), %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1        /* SL * FR                      */
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  0(%r9,%rax,8), %xmm2
        vsubsd  0(%r8,%rax,8), %xmm2, %xmm2
        vmulsd  %xmm7, %xmm2, %xmm2         /* SL*SR*(UR - UL)              */
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r14,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lhll
        jmp     .Lvisc

/* ---- plain physical flux copies --------------------------------------- */
.LoutFL:
        leaq    FL(%rbp), %rdx
        jmp     .Lcopy5
.LoutFR:
        leaq    FR(%rbp), %rdx
.Lcopy5:
        xorq    %rax, %rax
.Lcopyloop:
        vmovsd  0(%rdx,%rax,8), %xmm0
        vmovsd  %xmm0, 0(%r14,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lcopyloop
        jmp     .Lvisc

.Lflux_zero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  %xmm0, 8(%r14)
        vmovsd  %xmm0, 16(%r14)
        vmovsd  %xmm0, 24(%r14)
        vmovsd  %xmm0, 32(%r14)

/* ==========================================================================
 *  4. artificial viscosity, added on every face
 * ========================================================================== */
.Lvisc:
        UFLUX   %rsi, UL, FL                /* conserved vector of A        */
        leaq    56(%rsi), %rax
        UFLUX   %rax, UR, FR                /* conserved vector of B        */
        vmovsd  8(%rsi), %xmm0              /* uA                           */
        vsubsd  64(%rsi), %xmm0, %xmm0      /* uA - uB                      */
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0        /* nu                           */
        leaq    UL(%rbp), %rdx
        leaq    UR(%rbp), %rcx
        xorq    %rax, %rax
.Lvisc_add:
        vmovsd  0(%rdx,%rax,8), %xmm1
        vsubsd  0(%rcx,%rax,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  0(%r14,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, 0(%r14,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lvisc_add

        /* next face                                                        */
        addq    $120, %r10
        addq    $120, %r11
        addq    $56, %rsi
        addq    $8, %r13
        addq    $40, %r14
        incq    %rbx
        cmpq    %r15, %rbx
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

/* ------------------------------------------------------------------------ */
        .section .rodata
        .align  16
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.Lq1:           .double 1.0
.Lq2:           .double 2.0
.Lq3:           .double 3.0
.Lq4:           .double 4.0
.Lq5:           .double 5.0
.Lq6:           .double 6.0
.Lq7:           .double 7.0
.Lq11:          .double 11.0
.Lq025:         .double 0.25
.Lq05:          .double 0.5
.Lq01:          .double 0.1
.Lq03:          .double 0.3
.Lq06:          .double 0.6
.Lq085:         .double 0.85
.Lq075:         .double 0.75
.Lq1e36:        .double 1e-36
.Lq1e99:        .double 1e-99
                /* 13.0/12.0 rounded to the nearest double                  */
        .quad   0x3ff1555555555555
