/* ===========================================================================
 *  spark_faceflux
 *
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux);
 *
 *  x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *
 *  Entry registers:
 *      %rdi = n              %rsi = q
 *      %rdx = shock          %rcx = hybrid
 *      %xmm0 = tiny          %xmm1 = smalldens
 *      %xmm2 = smallpres     %xmm3 = cvisc
 *      %r8  = flux
 *
 *  q : 7 doubles per cell, offsets rho 0, u 8, v 16, w 24, p 32, ga 40,
 *      e 48.  Cell i starts at q + 56*(i+4) = %r12 + 56*i, %r12 = q + 224.
 *  shock : flag of cell i is shock[i+1].
 *  flux  : flux[5*f + v] = mass, x-mom, y-mom, z-mom, energy.
 * =========================================================================== */

/* ------------------------- fixed stack frame (from %rbp) --------------- */
        .equ    SHYB,   -48             /* hybrid (long)                   */
        .equ    STINY,  -56             /* tiny (double)                   */
        .equ    SSL,    -64             /* SL                              */
        .equ    SSR,    -72             /* SR                              */
        .equ    SQS,    -80             /* contact speed qs                */
        .equ    SPS,    -88             /* contact pressure ps             */
        .equ    SDEN1,  -96             /* 0.85 - 0.75                     */
        .equ    SDENS,  -104            /* smalldens                       */
        .equ    SPRES,  -112            /* smallpres                       */
        .equ    SVISC,  -120            /* cvisc                           */
        .equ    STAR,   -160            /* 5 doubles: star state           */
        .equ    UL,     -208            /* conserved vector, left side     */
        .equ    FL,     -256            /* physical flux, left side        */
        .equ    UR,     -304            /* conserved vector, right side    */
        .equ    FR,     -352            /* physical flux, right side       */

/* -------------------------------------------------------------------------
 *  UFLUX P UB FB
 *  conserved vector -> UB(%rbp) and physical flux -> FB(%rbp) of the 7-value
 *  state at address P (rho,u,v,w,p,gamma,e).  Both blocks hold 5 doubles.
 * ------------------------------------------------------------------------- */
        .macro  UFLUX   P, UB, FB
        vmovsd  0(\P), %xmm0                    /* rho                      */
        vmovsd  8(\P), %xmm1                    /* u                        */
        vmovsd  16(\P), %xmm2                   /* v                        */
        vmovsd  24(\P), %xmm3                   /* w                        */
        vmovsd  32(\P), %xmm4                   /* p                        */
        vmovsd  48(\P), %xmm5                   /* e                        */
        vmovsd  %xmm0, \UB(%rbp)                /* U0 = rho                 */
        vmulsd  %xmm1, %xmm0, %xmm6             /* rho u                    */
        vmovsd  %xmm6, \UB+8(%rbp)              /* U1                       */
        vmulsd  %xmm2, %xmm0, %xmm7             /* rho v                    */
        vmovsd  %xmm7, \UB+16(%rbp)             /* U2                       */
        vmulsd  %xmm3, %xmm0, %xmm8             /* rho w                    */
        vmovsd  %xmm8, \UB+24(%rbp)             /* U3                       */
        vmulsd  %xmm1, %xmm1, %xmm9
        vmulsd  %xmm2, %xmm2, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm3, %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9            /* u^2+v^2+w^2              */
        vmulsd  %xmm0, %xmm9, %xmm9             /* rho*(..)                 */
        vmulsd  .Lc05(%rip), %xmm9, %xmm9       /* * 0.5                    */
        vaddsd  %xmm5, %xmm9, %xmm9             /* E                        */
        vmovsd  %xmm9, \UB+32(%rbp)             /* U4                       */
        vmovsd  %xmm6, \FB(%rbp)                /* F0 = rho u               */
        vmulsd  %xmm1, %xmm6, %xmm10            /* rho u u                  */
        vaddsd  %xmm4, %xmm10, %xmm10           /*       + p                */
        vmovsd  %xmm10, \FB+8(%rbp)             /* F1                       */
        vmulsd  %xmm1, %xmm7, %xmm10            /* rho u v                  */
        vmovsd  %xmm10, \FB+16(%rbp)            /* F2                       */
        vmulsd  %xmm1, %xmm8, %xmm10            /* rho u w                  */
        vmovsd  %xmm10, \FB+24(%rbp)            /* F3                       */
        vaddsd  %xmm4, %xmm9, %xmm10            /* E + p                    */
        vmulsd  %xmm1, %xmm10, %xmm10           /* (E+p) u                  */
        vmovsd  %xmm10, \FB+32(%rbp)            /* F4                       */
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
        subq    $360, %rsp

        movq    %rdi, %r15                      /* n                        */
        leaq    224(%rsi), %r12                 /* base of cell 0           */
        movq    %rdx, %r13                      /* shock                    */
        movq    %r8, %r14                       /* flux                     */
        movq    %rcx, SHYB(%rbp)                /* hybrid                   */
        vmovsd  %xmm0, STINY(%rbp)              /* tiny                     */
        vmovsd  %xmm1, SDENS(%rbp)              /* smalldens                */
        vmovsd  %xmm2, SPRES(%rbp)              /* smallpres                */
        vmovsd  %xmm3, SVISC(%rbp)              /* cvisc                    */

        /* SDEN1 = 0.85 - 0.75 (evaluated in double arithmetic)            */
        vmovsd  .Lc085(%rip), %xmm0
        vsubsd  .Lc075(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, SDEN1(%rbp)

        /* dynamic buffers: states 120*(n+2), val 8*(n+4)                  */
        leaq    2(%r15), %rax
        imulq   $120, %rax, %rbx                /* states bytes             */
        leaq    4(%r15), %rax
        salq    $3, %rax                        /* val bytes                */
        addq    %rax, %rbx
        addq    $24, %rbx
        andq    $-16, %rbx
        subq    %rbx, %rsp                      /* %rsp = states base       */

/* ==========================================================================
 *  1.  flattening values  val[j] ,  j = -2 .. n+1
 * ========================================================================== */
        leaq    2(%r15), %r9
        imulq   $120, %r9, %r9
        addq    %rsp, %r9                       /* val base                 */
        leaq    -112(%r12), %r11                /* & cell j, j = -2         */
        movq    $-2, %r10                       /* j                        */
.Lval:
        vmovsd  88(%r11), %xmm0                 /* p[j+1]                   */
        vsubsd  -24(%r11), %xmm0, %xmm0         /* - p[j-1]                 */
        vandpd  .Labs(%rip), %xmm0, %xmm0       /* d                        */
        vmovsd  144(%r11), %xmm1                /* p[j+2]                   */
        vsubsd  -80(%r11), %xmm1, %xmm1         /* - p[j-2]                 */
        vandpd  .Labs(%rip), %xmm1, %xmm1
        vmaxsd  .Lc1e99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2             /* beta                     */
        vmovsd  40(%r11), %xmm3                 /* gamma[j]                 */
        vmulsd  32(%r11), %xmm3, %xmm3          /* gamma * p                */
        vdivsd  %xmm3, %xmm0, %xmm4             /* z                        */
        vmovsd  64(%r11), %xmm5                 /* u[j+1]                   */
        vmovsd  -48(%r11), %xmm6                /* u[j-1]                   */
        vucomisd %xmm6, %xmm5                   /* u[j+1] ? u[j-1]          */
        jae     .Lval_one
        /* t1 = clamp((0.85-beta)/(0.85-0.75), 0, 1)                       */
        vmovsd  .Lc085(%rip), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5
        vdivsd  SDEN1(%rbp), %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  .Lc1(%rip), %xmm5, %xmm5
        /* t2 = min((0.75-z)/(0.75-0.25), 1)                               */
        vmovsd  .Lc075(%rip), %xmm6
        vsubsd  %xmm4, %xmm6, %xmm6
        vdivsd  .Lc05(%rip), %xmm6, %xmm6
        vminsd  .Lc1(%rip), %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5             /* max(t1, t2)              */
        jmp     .Lval_store
.Lval_one:
        vmovsd  .Lc1(%rip), %xmm5
.Lval_store:
        leaq    2(%r10), %rax
        vmovsd  %xmm5, (%r9,%rax,8)
        incq    %r10
        addq    $56, %r11
        leaq    1(%r15), %rax
        cmpq    %rax, %r10
        jle     .Lval

/* ==========================================================================
 *  2.  reconstruction for cells c = -1 .. n   (entry k = c+1)
 *      entry:  +0 coefficient, +8..+56 right[7], +64..+112 left[7]
 * ========================================================================== */
        xorq    %rbx, %rbx                      /* k                        */
        movq    %rsp, %r11                      /* entry pointer            */
        leaq    2(%r15), %rdx
        imulq   $120, %rdx, %rdx
        addq    %rsp, %rdx                      /* val pointer              */
        leaq    -168(%r12), %r10                /* & cell (c-2)             */
.Lcell:
        vmovsd  (%rdx), %xmm0
        vminsd  8(%rdx), %xmm0, %xmm0
        vminsd  16(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)                   /* coefficient              */

        xorq    %rdi, %rdi                      /* v = 0 .. 6               */
.Lvar:
        vmovsd  0(%r10,%rdi,8), %xmm0           /* s0                       */
        vmovsd  56(%r10,%rdi,8), %xmm1          /* s1                       */
        vmovsd  112(%r10,%rdi,8), %xmm2         /* s2                       */
        vmovsd  168(%r10,%rdi,8), %xmm3         /* s3                       */
        vmovsd  224(%r10,%rdi,8), %xmm4         /* s4                       */

        /* ---- b1 ---- */
        vmulsd  .Lc2(%rip), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5             /* s0 - 2 s1 + s2           */
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Lc4(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  .Lc3(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6             /* s0 - 4 s1 + 3 s2         */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lc1312(%rip), %xmm5, %xmm5
        vmulsd  .Lc025(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm9             /* b1                       */
        /* ---- b2 ---- */
        vmulsd  .Lc2(%rip), %xmm2, %xmm5
        vsubsd  %xmm5, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5             /* s1 - 2 s2 + s3           */
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Lc1312(%rip), %xmm5, %xmm5
        vsubsd  %xmm3, %xmm1, %xmm6             /* s1 - s3                  */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lc025(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm10            /* b2                       */
        /* ---- b3 ---- */
        vmulsd  .Lc2(%rip), %xmm3, %xmm5
        vsubsd  %xmm5, %xmm2, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5             /* s2 - 2 s3 + s4           */
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Lc1312(%rip), %xmm5, %xmm5
        vmulsd  .Lc3(%rip), %xmm2, %xmm6
        vmulsd  .Lc4(%rip), %xmm3, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6             /* 3 s2 - 4 s3 + s4         */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lc025(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm11            /* b3                       */

        /* tau and smoothness coefficients */
        vsubsd  %xmm11, %xmm9, %xmm12
        vandpd  .Labs(%rip), %xmm12, %xmm12     /* tau                      */
        vaddsd  .Lc1e36(%rip), %xmm9, %xmm5
        vdivsd  %xmm5, %xmm12, %xmm5
        vaddsd  .Lc1(%rip), %xmm5, %xmm5        /* c1                       */
        vaddsd  .Lc1e36(%rip), %xmm10, %xmm6
        vdivsd  %xmm6, %xmm12, %xmm6
        vaddsd  .Lc1(%rip), %xmm6, %xmm6        /* c2                       */
        vaddsd  .Lc1e36(%rip), %xmm11, %xmm7
        vdivsd  %xmm7, %xmm12, %xmm7
        vaddsd  .Lc1(%rip), %xmm7, %xmm7        /* c3                       */

        /* ---------------- right face value ------------------------------ */
        vmulsd  .Lc2(%rip), %xmm0, %xmm8
        vmulsd  .Lc7(%rip), %xmm1, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vmulsd  .Lc11(%rip), %xmm2, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vdivsd  .Lc6(%rip), %xmm8, %xmm8        /* r1 = (2 s0-7 s1+11 s2)/6 */
        vmulsd  .Lc5(%rip), %xmm2, %xmm9
        vsubsd  %xmm1, %xmm9, %xmm9
        vmulsd  .Lc2(%rip), %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vdivsd  .Lc6(%rip), %xmm9, %xmm9        /* r2 = (-s1+5 s2+2 s3)/6   */
        vmulsd  .Lc2(%rip), %xmm2, %xmm10
        vmulsd  .Lc5(%rip), %xmm3, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vsubsd  %xmm4, %xmm10, %xmm10
        vdivsd  .Lc6(%rip), %xmm10, %xmm10      /* r3 = (2 s2+5 s3-s4)/6    */
        /* weights 0.1 c1 , 0.6 c2 , 0.3 c3                               */
        vmulsd  .Lc01(%rip), %xmm5, %xmm11      /* w1                       */
        vmulsd  .Lc06(%rip), %xmm6, %xmm12      /* w2                       */
        vmulsd  %xmm11, %xmm8, %xmm8
        vmulsd  %xmm12, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  .Lc03(%rip), %xmm7, %xmm9       /* w3                       */
        vmulsd  %xmm9, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8            /* numerator                */
        vaddsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm9, %xmm11, %xmm11           /* denominator              */
        vdivsd  %xmm11, %xmm8, %xmm8
        /* mix with the cell value                                         */
        vmovsd  (%r11), %xmm11                  /* coefficient              */
        vmovsd  .Lc1(%rip), %xmm12
        vsubsd  %xmm11, %xmm12, %xmm12          /* 1 - coefficient          */
        vmulsd  %xmm11, %xmm8, %xmm8
        vmulsd  %xmm12, %xmm2, %xmm12
        vaddsd  %xmm12, %xmm8, %xmm8
        vmovsd  %xmm8, 8(%r11,%rdi,8)           /* right face value         */

        /* ---------------- left face value ------------------------------- */
        vmulsd  .Lc5(%rip), %xmm1, %xmm8
        vsubsd  %xmm0, %xmm8, %xmm8
        vmulsd  .Lc2(%rip), %xmm2, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vdivsd  .Lc6(%rip), %xmm8, %xmm8        /* l1 = (-s0+5 s1+2 s2)/6   */
        vmulsd  .Lc2(%rip), %xmm1, %xmm9
        vmulsd  .Lc5(%rip), %xmm2, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vsubsd  %xmm3, %xmm9, %xmm9
        vdivsd  .Lc6(%rip), %xmm9, %xmm9        /* l2 = (2 s1+5 s2-s3)/6    */
        vmulsd  .Lc11(%rip), %xmm2, %xmm10
        vmulsd  .Lc7(%rip), %xmm3, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vmulsd  .Lc2(%rip), %xmm4, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vdivsd  .Lc6(%rip), %xmm10, %xmm10      /* l3 = (11 s2-7 s3+2 s4)/6 */
        /* weights 0.3 c1 , 0.6 c2 , 0.1 c3                               */
        vmulsd  .Lc03(%rip), %xmm5, %xmm11
        vmulsd  .Lc06(%rip), %xmm6, %xmm12
        vmulsd  %xmm11, %xmm8, %xmm8
        vmulsd  %xmm12, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  .Lc01(%rip), %xmm7, %xmm9
        vmulsd  %xmm9, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8
        vaddsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm9, %xmm11, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm8
        /* mix with the cell value                                         */
        vmovsd  (%r11), %xmm11
        vmovsd  .Lc1(%rip), %xmm12
        vsubsd  %xmm11, %xmm12, %xmm12
        vmulsd  %xmm11, %xmm8, %xmm8
        vmulsd  %xmm12, %xmm2, %xmm12
        vaddsd  %xmm12, %xmm8, %xmm8
        vmovsd  %xmm8, 64(%r11,%rdi,8)          /* left face value          */

        /* extremum test: (right - s2)*(s2 - left) <= 0 -> both = s2       */
        vmovsd  8(%r11,%rdi,8), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5
        vmovsd  64(%r11,%rdi,8), %xmm6
        vsubsd  %xmm6, %xmm2, %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vxorpd  %xmm7, %xmm7, %xmm7
        vucomisd %xmm7, %xmm5
        jbe     .Llim_reset
        jmp     .Llim_done
.Llim_reset:
        vmovsd  %xmm2, 8(%r11,%rdi,8)
        vmovsd  %xmm2, 64(%r11,%rdi,8)
.Llim_done:
        /* floors for density and pressure                                 */
        cmpq    $0, %rdi
        je      .Lfloor_rho
        cmpq    $4, %rdi
        je      .Lfloor_p
        jmp     .Lvar_next
.Lfloor_rho:
        vmovsd  8(%r11,%rdi,8), %xmm5
        vmaxsd  SDENS(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r11,%rdi,8)
        vmovsd  64(%r11,%rdi,8), %xmm5
        vmaxsd  SDENS(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, 64(%r11,%rdi,8)
        jmp     .Lvar_next
.Lfloor_p:
        vmovsd  8(%r11,%rdi,8), %xmm5
        vmaxsd  SPRES(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r11,%rdi,8)
        vmovsd  64(%r11,%rdi,8), %xmm5
        vmaxsd  SPRES(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, 64(%r11,%rdi,8)
.Lvar_next:
        incq    %rdi
        cmpq    $7, %rdi
        jl      .Lvar

        addq    $120, %r11
        addq    $8, %rdx
        addq    $56, %r10
        incq    %rbx
        leaq    1(%r15), %rax
        cmpq    %rax, %rbx
        jle     .Lcell

/* ==========================================================================
 *  3. + 4.   faces f = 0 .. n
 *      left  state = right face value of cell f-1
 *      right state = left  face value of cell f
 * ========================================================================== */
        xorq    %rbx, %rbx                      /* f                        */
        movq    %rsp, %r10
        addq    $8, %r10                        /* left state pointer       */
        movq    %rsp, %r11
        addq    $184, %r11                      /* right state pointer      */
        leaq    -56(%r12), %rsi                 /* q cell f-1               */
.Lface:
        /* tiny test: densities and pressures are guaranteed > 0            */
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

        /* sound speeds and Davis wave speed estimates                      */
        vmovsd  40(%r10), %xmm0
        vmulsd  32(%r10), %xmm0, %xmm0
        vdivsd  (%r10), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0             /* aL                       */
        vmovsd  40(%r11), %xmm1
        vmulsd  32(%r11), %xmm1, %xmm1
        vdivsd  (%r11), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1             /* aR                       */
        vmovsd  8(%r10), %xmm2                  /* uL                       */
        vmovsd  8(%r11), %xmm3                  /* uR                       */
        vsubsd  %xmm0, %xmm2, %xmm4
        vsubsd  %xmm1, %xmm3, %xmm5
        vminsd  %xmm5, %xmm4, %xmm6             /* SL = min(u-a)            */
        vmovsd  %xmm6, SSL(%rbp)
        vaddsd  %xmm0, %xmm2, %xmm4
        vaddsd  %xmm1, %xmm3, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm6             /* SR = max(u+a)            */
        vmovsd  %xmm6, SSR(%rbp)

        /* conserved vectors and physical fluxes of both sides              */
        UFLUX   %r10, UL, FL
        UFLUX   %r11, UR, FR

        /* solver selection                                                 */
        cmpq    $0, SHYB(%rbp)
        je      .Lnonhy
        cmpq    $0, (%r13)                      /* shock: cell f-1          */
        jne     .Lhy
        cmpq    $0, 8(%r13)                     /* shock: cell f            */
        jne     .Lhy

/* ---- HLLC ------------------------------------------------------------- */
.Lnonhy:
        vmovsd  SSL(%rbp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0                   /* SL >= 0 ?                */
        jae     .LoutFL

        vmovsd  SSR(%rbp), %xmm1
        vsubsd  8(%r11), %xmm1, %xmm1           /* tR = SR - uR             */
        vmovsd  SSL(%rbp), %xmm2
        vsubsd  8(%r10), %xmm2, %xmm2           /* tL = SL - uL             */
        vmovsd  (%r11), %xmm3
        vmulsd  8(%r11), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3             /* rhoR uR tR               */
        vmovsd  (%r10), %xmm4
        vmulsd  8(%r10), %xmm4, %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4             /* rhoL uL tL               */
        vsubsd  %xmm4, %xmm3, %xmm3
        vaddsd  32(%r10), %xmm3, %xmm3          /* + pL                     */
        vsubsd  32(%r11), %xmm3, %xmm3          /* - pR   = numerator       */
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5             /* rhoR tR                  */
        vmovsd  (%r10), %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6             /* rhoL tL                  */
        vsubsd  %xmm6, %xmm5, %xmm5             /* denominator              */
        vdivsd  %xmm5, %xmm3, %xmm7             /* qs                       */
        vmovsd  %xmm7, SQS(%rbp)
        vsubsd  8(%r10), %xmm7, %xmm8           /* qs - uL                  */
        vmulsd  %xmm6, %xmm8, %xmm8
        vaddsd  32(%r10), %xmm8, %xmm8          /* ps                       */
        vmovsd  %xmm8, SPS(%rbp)

        vxorpd  %xmm0, %xmm0, %xmm0
        vucomisd %xmm0, %xmm7                   /* qs >= 0 ?                */
        jae     .LstarL
        vmovsd  SSR(%rbp), %xmm1
        vucomisd %xmm0, %xmm1                   /* SR >= 0 ?                */
        jae     .LstarR
        jmp     .LoutFR

.LstarL:
        vmovsd  SSL(%rbp), %xmm10               /* S = SL                   */
        movq    %r10, %rax
        leaq    UL(%rbp), %r8
        leaq    FL(%rbp), %r9
        jmp     .Lstar
.LstarR:
        vmovsd  SSR(%rbp), %xmm10               /* S = SR                   */
        movq    %r11, %rax
        leaq    UR(%rbp), %r8
        leaq    FR(%rbp), %r9
.Lstar:
        vmovsd  SQS(%rbp), %xmm5                /* qs                       */
        vmovsd  SPS(%rbp), %xmm6                /* ps                       */
        vmovsd  8(%rax), %xmm0                  /* u                        */
        vsubsd  %xmm5, %xmm10, %xmm1            /* S - qs                   */
        vsubsd  %xmm0, %xmm10, %xmm2            /* S - u                    */
        vdivsd  %xmm1, %xmm2, %xmm2             /* r                        */
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3             /* rho r                    */
        vmovsd  %xmm3, STAR+0(%rbp)
        vmulsd  %xmm5, %xmm3, %xmm3             /* rho r qs                 */
        vmovsd  %xmm3, STAR+8(%rbp)
        vmulsd  16(%r8), %xmm2, %xmm3           /* (rho v) r                */
        vmovsd  %xmm3, STAR+16(%rbp)
        vmulsd  24(%r8), %xmm2, %xmm3           /* (rho w) r                */
        vmovsd  %xmm3, STAR+24(%rbp)
        vmulsd  32(%r8), %xmm2, %xmm3           /* E r                      */
        vmulsd  %xmm6, %xmm5, %xmm4             /* ps qs                    */
        vmulsd  32(%rax), %xmm0, %xmm6          /* p u                      */
        vsubsd  %xmm6, %xmm4, %xmm4
        vdivsd  %xmm1, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3             /* star energy              */
        vmovsd  %xmm3, STAR+32(%rbp)

        xorq    %rdi, %rdi
.Lstarout:
        vmovsd  STAR(%rbp,%rdi,8), %xmm0
        vsubsd  (%r8,%rdi,8), %xmm0, %xmm0
        vmulsd  %xmm10, %xmm0, %xmm0
        vaddsd  (%r9,%rdi,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rdi,8)
        incq    %rdi
        cmpq    $5, %rdi
        jl      .Lstarout
        jmp     .Lvisc

/* ---- hybrid shock branch --------------------------------------------- */
.Lhy:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  SSL(%rbp), %xmm1
        vucomisd %xmm0, %xmm1                   /* SL > 0 ?                 */
        ja      .LoutFL
        vmovsd  SSR(%rbp), %xmm1
        vucomisd %xmm0, %xmm1                   /* SR < 0 ?                 */
        jb      .LoutFR
        vmovsd  SSL(%rbp), %xmm10
        vmovsd  SSR(%rbp), %xmm11
        vsubsd  %xmm10, %xmm11, %xmm6           /* SR - SL                  */
        vmulsd  %xmm10, %xmm11, %xmm7           /* SL * SR                  */
        xorq    %rdi, %rdi
.Lhll:
        vmovsd  FL(%rbp,%rdi,8), %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0            /* SR * FL                  */
        vmovsd  FR(%rbp,%rdi,8), %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1            /* SL * FR                  */
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  UR(%rbp,%rdi,8), %xmm2
        vsubsd  UL(%rbp,%rdi,8), %xmm2, %xmm2
        vmulsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rdi,8)
        incq    %rdi
        cmpq    $5, %rdi
        jl      .Lhll
        jmp     .Lvisc

/* ---- plain physical flux copies --------------------------------------- */
.LoutFL:
        leaq    FL(%rbp), %r8
        jmp     .Lcopy
.LoutFR:
        leaq    FR(%rbp), %r8
.Lcopy:
        xorq    %rdi, %rdi
.Lcopy1:
        vmovsd  (%r8,%rdi,8), %xmm0
        vmovsd  %xmm0, (%r14,%rdi,8)
        incq    %rdi
        cmpq    $5, %rdi
        jl      .Lcopy1
        jmp     .Lvisc

.Lflux_zero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  %xmm0, 8(%r14)
        vmovsd  %xmm0, 16(%r14)
        vmovsd  %xmm0, 24(%r14)
        vmovsd  %xmm0, 32(%r14)

/* ==========================================================================
 *  4.  artificial viscosity, added to every face
 * ========================================================================== */
.Lvisc:
        UFLUX   %rsi, UL, FL                    /* cell f-1                 */
        leaq    56(%rsi), %rax
        UFLUX   %rax, UR, FR                    /* cell f                   */
        vmovsd  8(%rsi), %xmm0                  /* uA                       */
        vsubsd  64(%rsi), %xmm0, %xmm0          /* uA - uB                  */
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  SVISC(%rbp), %xmm0, %xmm0       /* nu                       */
        xorq    %rdi, %rdi
.Lviscadd:
        vmovsd  UL(%rbp,%rdi,8), %xmm1
        vsubsd  UR(%rbp,%rdi,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r14,%rdi,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%rdi,8)
        incq    %rdi
        cmpq    $5, %rdi
        jl      .Lviscadd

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
.Lc1:           .double 1.0
.Lc2:           .double 2.0
.Lc3:           .double 3.0
.Lc4:           .double 4.0
.Lc5:           .double 5.0
.Lc6:           .double 6.0
.Lc7:           .double 7.0
.Lc11:          .double 11.0
.Lc025:         .double 0.25
.Lc05:          .double 0.5
.Lc01:          .double 0.1
.Lc03:          .double 0.3
.Lc06:          .double 0.6
.Lc085:         .double 0.85
.Lc075:         .double 0.75
.Lc1e36:        .double 1e-36
.Lc1e99:        .double 1e-99
        /* 13.0/12.0 rounded to nearest double: 0x3ff1555555555555 */
.Lc1312:        .quad   0x3ff1555555555555

        .section .note.GNU-stack,"",@progbits
