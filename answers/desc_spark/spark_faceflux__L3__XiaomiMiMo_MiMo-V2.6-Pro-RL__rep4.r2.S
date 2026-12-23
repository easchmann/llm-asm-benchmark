/* ===========================================================================
 *  spark_faceflux
 *
 *  void spark_faceflux(long n, const double *q, const long *shock,
 *                      long hybrid, double tiny, double smalldens,
 *                      double smallpres, double cvisc, double *flux);
 *
 *  x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *
 *  q holds 7 doubles per cell in the order rho, u, v, w, p, gamma, e.
 *  Cell i is at q + 56*(i+4) = qb + 56*i  with qb = q + 224.
 *  shock[i+1] is the flag of cell i.  flux[5*f+v] is flux component v of face f.
 * =========================================================================== */

/* ---- scratch slots (all distinct) ------------------------------------- */
        .equ    SSL,    -8          /* SL                                  */
        .equ    SSR,    -16         /* SR                                  */
        .equ    HYB,    -24         /* hybrid flag                         */
        .equ    UL,     -64         /* U_L[5]: -64,-56,-48,-40,-32         */
        .equ    FL,     -104        /* F_L[5]: -104 ... -72   ( = UL - 40 )*/
        .equ    UR,     -176        /* U_R[5]: -176 ... -144               */
        .equ    FR,     -216        /* F_R[5]: -216 ... -184  ( = UR - 40 )*/

/* -------------------------------------------------------------------------
 *  UFLUX P UOFF FOFF
 *  conserved vector U[5] and physical flux F[5] of the 7-value face state at
 *  address P  (rho,u,v,w,p,gamma,e).  Result: U -> UOFF(%rbp), F -> FOFF(%rbp)
 * ------------------------------------------------------------------------- */
        .macro  UFLUX P UOFF FOFF
        vmovsd  0(\P), %xmm0                /* rho                */
        vmovsd  8(\P), %xmm1                /* u                  */
        vmovsd  16(\P), %xmm2               /* v                  */
        vmovsd  24(\P), %xmm3               /* w                  */
        vmovsd  32(\P), %xmm4               /* p                  */
        vmovsd  48(\P), %xmm5               /* e                  */
        vmulsd  %xmm1, %xmm0, %xmm6         /* rho u              */
        vmulsd  %xmm2, %xmm0, %xmm7         /* rho v              */
        vmulsd  %xmm3, %xmm0, %xmm8         /* rho w              */
        vmulsd  %xmm1, %xmm1, %xmm9         /* u^2                */
        vmulsd  %xmm2, %xmm2, %xmm10        /* v^2                */
        vaddsd  %xmm10, %xmm9, %xmm9        /* u^2+v^2            */
        vmulsd  %xmm3, %xmm3, %xmm10        /* w^2                */
        vaddsd  %xmm10, %xmm9, %xmm9        /* u^2+v^2+w^2        */
        vmulsd  %xmm0, %xmm9, %xmm9         /* rho*(..)           */
        vmulsd  .Lq05(%rip), %xmm9, %xmm9   /* 0.5*rho*(..)       */
        vaddsd  %xmm5, %xmm9, %xmm9         /* E                  */
        vmovsd  %xmm0, \UOFF+0(%rbp)
        vmovsd  %xmm6, \UOFF+8(%rbp)
        vmovsd  %xmm7, \UOFF+16(%rbp)
        vmovsd  %xmm8, \UOFF+24(%rbp)
        vmovsd  %xmm9, \UOFF+32(%rbp)
        vmovsd  %xmm6, \FOFF+0(%rbp)        /* rho u              */
        vmulsd  %xmm1, %xmm6, %xmm10        /* rho u u            */
        vaddsd  %xmm4, %xmm10, %xmm10       /* + p                */
        vmovsd  %xmm10, \FOFF+8(%rbp)
        vmulsd  %xmm1, %xmm7, %xmm10        /* rho u v            */
        vmovsd  %xmm10, \FOFF+16(%rbp)
        vmulsd  %xmm1, %xmm8, %xmm10        /* rho u w            */
        vmovsd  %xmm10, \FOFF+24(%rbp)
        vaddsd  %xmm4, %xmm9, %xmm10        /* E + p              */
        vmulsd  %xmm1, %xmm10, %xmm10       /* (E+p) u            */
        vmovsd  %xmm10, \FOFF+32(%rbp)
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
        subq    $256, %rsp
        andq    $-32, %rsp

        vmovapd %xmm0, %xmm12               /* tiny      */
        vmovapd %xmm1, %xmm13               /* smalldens */
        vmovapd %xmm2, %xmm14               /* smallpres */
        vmovapd %xmm3, %xmm15               /* cvisc     */
        movq    %rcx, HYB(%rbp)             /* hybrid    */
        movq    %rdi, %r15                  /* n         */
        leaq    224(%rsi), %r12             /* qb        */
        movq    %rdx, %r13                  /* shock     */
        movq    %r8,  %r14                  /* flux      */

        /* dynamic buffers
             states : 120*(n+2) bytes   (coef + right[7] + left[7]) per cell
             val    :   8*(n+4) bytes   (flattening values for j=-2..n+1) */
        leaq    2(%r15), %rax
        imulq   $120, %rax, %rbx            /* state buffer bytes         */
        leaq    4(%r15), %rax
        salq    $3, %rax
        addq    %rbx, %rax
        addq    $32, %rax
        andq    $-16, %rax
        subq    %rax, %rsp
        movq    %rsp, %r8                   /* states base                */
        leaq    (%r8,%rbx), %r9             /* val base                   */

/* ==========================================================================
 *  1. flattening values  val[j],  j = -2 .. n+1
 * ========================================================================== */
        movq    $-2, %r10
.Lval:
        imulq   $56, %r10, %rax
        addq    %r12, %rax                  /* & cell j                   */
        /* d = |p[j+1] - p[j-1]| */
        vmovsd  88(%rax), %xmm0             /* p[j+1]   (cell j+1 = +56)  */
        vsubsd  -24(%rax), %xmm0, %xmm0     /* - p[j-1]                   */
        vandpd  .Labs64(%rip), %xmm0, %xmm0
        /* denom = max(|p[j+2] - p[j-2]|, 1e-99) */
        vmovsd  144(%rax), %xmm1            /* p[j+2]                     */
        vsubsd  -80(%rax), %xmm1, %xmm1     /* - p[j-2]                   */
        vandpd  .Labs64(%rip), %xmm1, %xmm1
        vmaxsd  .Lq1e99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2         /* beta                       */
        /* z = d / (gamma[j] * p[j]) */
        vmovsd  40(%rax), %xmm3             /* gamma[j]                   */
        vmulsd  32(%rax), %xmm3, %xmm3      /* * p[j]                     */
        vdivsd  %xmm3, %xmm0, %xmm4         /* z                          */
        /* u[j+1] < u[j-1] ? */
        vmovsd  64(%rax), %xmm5             /* u[j+1]                     */
        vucomisd -48(%rax), %xmm5           /* u[j-1]                     */
        jae     .Lval_one
        /* t1 = clamp((0.85 - beta)/0.1, 0, 1) */
        vmovsd  .Lq085(%rip), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5
        vdivsd  .Lq1e0(%rip), %xmm5, %xmm5  /* /(0.85-0.75)               */
        vxorpd  %xmm6, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  .Lq1(%rip), %xmm5, %xmm5
        /* t2 = min((0.75 - z)/0.5, 1) */
        vmovsd  .Lq075(%rip), %xmm6
        vsubsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm6, %xmm6         /* /(0.75-0.25) == *2         */
        vminsd  .Lq1(%rip), %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5         /* max(t1,t2)                 */
        jmp     .Lval_store
.Lval_one:
        vmovsd  .Lq1(%rip), %xmm5
.Lval_store:
        leaq    2(%r10), %rax
        vmovsd  %xmm5, (%r9,%rax,8)         /* val[j] = valbuf[j+2]       */
        incq    %r10
        leaq    1(%r15), %rax
        cmpq    %rax, %r10
        jle     .Lval

/* ==========================================================================
 *  2. reconstruction for cells c = -1 .. n   (entry index k = c+1)
 * ========================================================================== */
        xorq    %rbx, %rbx                  /* k                          */
        movq    %r8, %r11                   /* state entry                */
        movq    %r9, %rdx                   /* val pointer                */
        leaq    -168(%r12), %r10            /* & cell (c-2)               */
.Lcell:
        /* coefficient = min(val[c-1], val[c], val[c+1]) */
        vmovsd  (%rdx), %xmm0
        vminsd  8(%rdx), %xmm0, %xmm0
        vminsd  16(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)

        xorq    %rdi, %rdi                  /* v = 0..6                   */
.Lvar:
        vmovsd  56(%r10,%rdi,8), %xmm1      /* s1                         */
        vmovsd  112(%r10,%rdi,8), %xmm2     /* s2                         */
        vmovsd  168(%r10,%rdi,8), %xmm3     /* s3                         */
        vmovsd  224(%r10,%rdi,8), %xmm4     /* s4                         */
        vmovsd  0(%r10,%rdi,8), %xmm0       /* s0                         */

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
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
        vaddsd  %xmm6, %xmm5, %xmm5         /* b1                         */

        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        vmulsd  .Lq2(%rip), %xmm2, %xmm6
        vsubsd  %xmm6, %xmm1, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lq1312(%rip), %xmm6, %xmm6
        vsubsd  %xmm3, %xmm1, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Lq025(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6         /* b2                         */

        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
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
        vaddsd  %xmm8, %xmm7, %xmm7         /* b3                         */

        /* tau = |b1 - b3| , c_k = 1 + tau/(b_k + 1e-36) */
        vsubsd  %xmm7, %xmm5, %xmm8
        vandpd  .Labs64(%rip), %xmm8, %xmm8 /* tau                        */
        vaddsd  .Lq1e36(%rip), %xmm5, %xmm9
        vdivsd  %xmm9, %xmm8, %xmm9
        vaddsd  .Lq1(%rip), %xmm9, %xmm9    /* c1                         */
        vaddsd  .Lq1e36(%rip), %xmm6, %xmm10
        vdivsd  %xmm10, %xmm8, %xmm10
        vaddsd  .Lq1(%rip), %xmm10, %xmm10  /* c2                         */
        vaddsd  .Lq1e36(%rip), %xmm7, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm11
        vaddsd  .Lq1(%rip), %xmm11, %xmm11  /* c3                         */

        /* ---------------- right face value ---------------- */
        /* r1 = (2s0 - 7s1 + 11s2)/6 */
        vmulsd  .Lq2(%rip), %xmm0, %xmm5
        vmulsd  .Lq7(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  .Lq11(%rip), %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lq6(%rip), %xmm5, %xmm5
        /* r2 = (-s1 + 5s2 + 2s3)/6 */
        vmulsd  .Lq5(%rip), %xmm2, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6
        vmulsd  .Lq2(%rip), %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vdivsd  .Lq6(%rip), %xmm6, %xmm6
        /* r3 = (2s2 + 5s3 - s4)/6 */
        vmulsd  .Lq2(%rip), %xmm2, %xmm7
        vmulsd  .Lq5(%rip), %xmm3, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vsubsd  %xmm4, %xmm7, %xmm7
        vdivsd  .Lq6(%rip), %xmm7, %xmm7
        /* weights 0.1 c1, 0.6 c2, 0.3 c3 */
        vmulsd  .Lq01(%rip), %xmm9, %xmm8
        vmulsd  %xmm8, %xmm5, %xmm5
        vmulsd  .Lq06(%rip), %xmm10, %xmm8
        vmulsd  %xmm8, %xmm6, %xmm6
        vmulsd  .Lq03(%rip), %xmm11, %xmm8
        vmulsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm7, %xmm5, %xmm5         /* numerator                  */
        vmulsd  .Lq01(%rip), %xmm9, %xmm6
        vmulsd  .Lq06(%rip), %xmm10, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  .Lq03(%rip), %xmm11, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6         /* denominator                */
        vdivsd  %xmm6, %xmm5, %xmm5
        /* mix with cell value */
        vmovsd  (%r11), %xmm6               /* coefficient                */
        vmovsd  .Lq1(%rip), %xmm7
        vsubsd  %xmm6, %xmm7, %xmm7
        vmulsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r11,%rdi,8)       /* right face value           */

        /* ---------------- left face value ---------------- */
        /* l1 = (-s0 + 5s1 + 2s2)/6 */
        vmulsd  .Lq5(%rip), %xmm1, %xmm5
        vsubsd  %xmm0, %xmm5, %xmm5
        vmulsd  .Lq2(%rip), %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lq6(%rip), %xmm5, %xmm5
        /* l2 = (2s1 + 5s2 - s3)/6 */
        vmulsd  .Lq5(%rip), %xmm2, %xmm6
        vmulsd  .Lq2(%rip), %xmm1, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6
        vdivsd  .Lq6(%rip), %xmm6, %xmm6
        /* l3 = (11s2 - 7s3 + 2s4)/6 */
        vmulsd  .Lq11(%rip), %xmm2, %xmm7
        vmulsd  .Lq7(%rip), %xmm3, %xmm8
        vsubsd  %xmm8, %xmm7, %xmm7
        vmulsd  .Lq2(%rip), %xmm4, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vdivsd  .Lq6(%rip), %xmm7, %xmm7
        /* weights 0.3 c1, 0.6 c2, 0.1 c3 */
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
        /* mix with cell value */
        vmovsd  (%r11), %xmm6
        vmovsd  .Lq1(%rip), %xmm7
        vsubsd  %xmm6, %xmm7, %xmm7
        vmulsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        vmovsd  %xmm5, 64(%r11,%rdi,8)      /* left face value            */

        /* extremum check */
        vmovsd  8(%r11,%rdi,8), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5         /* right - s2                 */
        vmovsd  64(%r11,%rdi,8), %xmm6
        vsubsd  %xmm6, %xmm2, %xmm7         /* s2 - left                  */
        vmulsd  %xmm7, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vucomisd %xmm6, %xmm5
        jbe     .Llim_reset
        jmp     .Llim_done
.Llim_reset:
        vmovsd  %xmm2, 8(%r11,%rdi,8)
        vmovsd  %xmm2, 64(%r11,%rdi,8)
.Llim_done:
        /* floors */
        cmpq    $0, %rdi
        je      .Lfloor_dens
        cmpq    $4, %rdi
        je      .Lfloor_pres
        jmp     .Lvar_next
.Lfloor_dens:
        vmovsd  8(%r11,%rdi,8), %xmm5
        vmaxsd  %xmm13, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r11,%rdi,8)
        vmovsd  64(%r11,%rdi,8), %xmm5
        vmaxsd  %xmm13, %xmm5, %xmm5
        vmovsd  %xmm5, 64(%r11,%rdi,8)
        jmp     .Lvar_next
.Lfloor_pres:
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

        /* next cell */
        addq    $120, %r11
        addq    $8, %rdx
        addq    $56, %r10
        incq    %rbx
        leaq    1(%r15), %rax
        cmpq    %rax, %rbx
        jle     .Lcell

/* ==========================================================================
 *  3. + 4.   faces f = 0 .. n
 * ========================================================================== */
        xorq    %rbx, %rbx                  /* f                          */
        leaq    8(%r8), %r10                /* left state (right face of f-1) */
        leaq    184(%r8), %r11              /* right state (left face of f)   */
        leaq    -56(%r12), %rsi             /* q cell f-1                 */

.Lface:
        /* tiny check on both densities and both pressures */
        vmovsd  (%r10), %xmm0
        vucomisd %xmm12, %xmm0
        jb      .Lflux_zero
        vmovsd  32(%r10), %xmm0
        vucomisd %xmm12, %xmm0
        jb      .Lflux_zero
        vmovsd  (%r11), %xmm0
        vucomisd %xmm12, %xmm0
        jb      .Lflux_zero
        vmovsd  32(%r11), %xmm0
        vucomisd %xmm12, %xmm0
        jb      .Lflux_zero

        /* sound speeds */
        vmovsd  40(%r10), %xmm0
        vmulsd  32(%r10), %xmm0, %xmm0
        vdivsd  (%r10), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0         /* aL                         */
        vmovsd  40(%r11), %xmm1
        vmulsd  32(%r11), %xmm1, %xmm1
        vdivsd  (%r11), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1         /* aR                         */
        vmovsd  8(%r10), %xmm2              /* uL                         */
        vmovsd  8(%r11), %xmm3              /* uR                         */
        vsubsd  %xmm0, %xmm2, %xmm4
        vsubsd  %xmm1, %xmm3, %xmm5
        vminsd  %xmm5, %xmm4, %xmm6         /* SL                         */
        vmovsd  %xmm6, SSL(%rbp)
        vaddsd  %xmm0, %xmm2, %xmm4
        vaddsd  %xmm1, %xmm3, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm6         /* SR                         */
        vmovsd  %xmm6, SSR(%rbp)

        /* conserved vectors and physical fluxes of both sides */
        UFLUX   %r10, UL, FL
        UFLUX   %r11, UR, FR

        /* hybrid / shock selection */
        cmpq    $0, HYB(%rbp)
        je      .Lnonhy
        cmpq    $0, 0(%r13)                 /* shock[f]   : cell f-1      */
        jne     .Lhy
        cmpq    $0, 8(%r13)                 /* shock[f+1] : cell f        */
        jne     .Lhy

/* ---- non-hybrid: HLLC -------------------------------------------------- */
.Lnonhy:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  SSL(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* SL >= 0 ?                  */
        jae     .LoutFL
        /* tL = SL - uL , tR = SR - uR */
        vmovsd  8(%r10), %xmm2              /* uL                         */
        vsubsd  %xmm2, %xmm1, %xmm1         /* tL                         */
        vmovsd  SSR(%rbp), %xmm3
        vmovsd  8(%r11), %xmm4              /* uR                         */
        vsubsd  %xmm4, %xmm3, %xmm3         /* tR                         */
        vmovsd  (%r11), %xmm5               /* rhoR                       */
        vmulsd  %xmm3, %xmm5, %xmm6         /* rhoR tR                    */
        vmovsd  (%r10), %xmm7               /* rhoL                       */
        vmulsd  %xmm1, %xmm7, %xmm8         /* rhoL tL                    */
        vsubsd  %xmm8, %xmm6, %xmm9         /* den                        */
        /* num = rhoR uR tR - rhoL uL tL + pL - pR */
        vmulsd  %xmm4, %xmm6, %xmm6         /* rhoR uR tR                 */
        vmulsd  %xmm2, %xmm8, %xmm3         /* rhoL uL tL                 */
        vsubsd  %xmm3, %xmm6, %xmm6
        vaddsd  32(%r10), %xmm6, %xmm6      /* + pL                       */
        vsubsd  32(%r11), %xmm6, %xmm6      /* - pR                       */
        vdivsd  %xmm9, %xmm6, %xmm10        /* qs                         */
        /* ps = rhoL tL (qs - uL) + pL */
        vsubsd  %xmm2, %xmm10, %xmm11       /* qs - uL                    */
        vmulsd  %xmm8, %xmm11, %xmm11
        vaddsd  32(%r10), %xmm11, %xmm11    /* ps                         */
        /* choose side */
        vxorpd  %xmm0, %xmm0, %xmm0
        vucomisd %xmm0, %xmm10              /* qs >= 0 ?                  */
        jae     .LstarL
        vmovsd  SSR(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* SR >= 0 ?                  */
        jae     .LstarR
        jmp     .LoutFR

.LstarL:
        leaq    UL(%rbp), %rdx
        movq    %r10, %rax
        vmovsd  SSL(%rbp), %xmm8            /* S = SL                     */
        jmp     .Lstar
.LstarR:
        leaq    UR(%rbp), %rdx
        movq    %r11, %rax
        vmovsd  SSR(%rbp), %xmm8            /* S = SR                     */

.Lstar:
        /* %rax = chosen state, %rdx = chosen U block (F at %rdx - 40)     */
        vmovsd  8(%rax), %xmm0              /* u                          */
        vsubsd  %xmm10, %xmm8, %xmm1        /* S - qs                     */
        vsubsd  %xmm0, %xmm8, %xmm2         /* S - u                      */
        vdivsd  %xmm1, %xmm2, %xmm3         /* r                          */
        vmovsd  (%rax), %xmm4               /* rho                        */
        vmulsd  %xmm3, %xmm4, %xmm5         /* star0 = rho r              */
        vmulsd  %xmm10, %xmm5, %xmm6        /* star1 = rho r qs           */
        vmulsd  16(%rdx), %xmm3, %xmm7      /* star2 = (rho v) r          */
        vmulsd  24(%rdx), %xmm3, %xmm9      /* star3 = (rho w) r          */
        /* star4 = E r + (ps qs - p u)/(S - qs) */
        vmulsd  %xmm11, %xmm10, %xmm2       /* ps qs                      */
        vmulsd  32(%rax), %xmm0, %xmm0      /* p u                        */
        vsubsd  %xmm0, %xmm2, %xmm2
        vdivsd  %xmm1, %xmm2, %xmm2
        vmulsd  32(%rdx), %xmm3, %xmm0      /* E r                        */
        vaddsd  %xmm2, %xmm0, %xmm0         /* star4                      */
        /* flux = F + S*(star - U) */
        vmovsd  -40(%rdx), %xmm1
        vsubsd  0(%rdx), %xmm5, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 0(%r14)

        vmovsd  -32(%rdx), %xmm1
        vsubsd  8(%rdx), %xmm6, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 8(%r14)

        vmovsd  -24(%rdx), %xmm1
        vsubsd  16(%rdx), %xmm7, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 16(%r14)

        vmovsd  -16(%rdx), %xmm1
        vsubsd  24(%rdx), %xmm9, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 24(%r14)

        vmovsd  -8(%rdx), %xmm1
        vsubsd  32(%rdx), %xmm0, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 32(%r14)
        jmp     .Lvisc

/* ---- hybrid: Davis / HLL ------------------------------------------------ */
.Lhy:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  SSL(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* SL > 0 ?                   */
        ja      .LoutFL
        vmovsd  SSR(%rbp), %xmm1
        vucomisd %xmm0, %xmm1               /* SR < 0 ?                   */
        jb      .LoutFR
        /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
        vmovsd  SSL(%rbp), %xmm10           /* SL                         */
        vmovsd  SSR(%rbp), %xmm11           /* SR                         */
        vsubsd  %xmm10, %xmm11, %xmm6       /* SR - SL                    */
        vmulsd  %xmm10, %xmm11, %xmm7       /* SL * SR                    */
        xorq    %rax, %rax
.Lhll:
        vmovsd  FL(%rbp,%rax,8), %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0        /* SR * FL                    */
        vmovsd  FR(%rbp,%rax,8), %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1        /* SL * FR                    */
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  UR(%rbp,%rax,8), %xmm2
        vmovsd  UL(%rbp,%rax,8), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2         /* UR - UL                    */
        vmulsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r14,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lhll
        jmp     .Lvisc

/* ---- plain flux copies -------------------------------------------------- */
.LoutFL:
        vmovsd  FL(%rbp), %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  FL+8(%rbp), %xmm0
        vmovsd  %xmm0, 8(%r14)
        vmovsd  FL+16(%rbp), %xmm0
        vmovsd  %xmm0, 16(%r14)
        vmovsd  FL+24(%rbp), %xmm0
        vmovsd  %xmm0, 24(%r14)
        vmovsd  FL+32(%rbp), %xmm0
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lvisc
.LoutFR:
        vmovsd  FR(%rbp), %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  FR+8(%rbp), %xmm0
        vmovsd  %xmm0, 8(%r14)
        vmovsd  FR+16(%rbp), %xmm0
        vmovsd  %xmm0, 16(%r14)
        vmovsd  FR+24(%rbp), %xmm0
        vmovsd  %xmm0, 24(%r14)
        vmovsd  FR+32(%rbp), %xmm0
        vmovsd  %xmm0, 32(%r14)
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
        UFLUX   %rsi, UL, FL                /* conserved vector of A      */
        leaq    56(%rsi), %rax
        UFLUX   %rax, UR, FR                /* conserved vector of B      */
        vmovsd  8(%rsi), %xmm0              /* uA                         */
        vsubsd  64(%rsi), %xmm0, %xmm0      /* uA - uB                    */
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0        /* nu                         */
        xorq    %rax, %rax
.Lvisc_add:
        vmovsd  UL(%rbp,%rax,8), %xmm1
        vsubsd  UR(%rbp,%rax,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  0(%r14,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, 0(%r14,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lvisc_add

        /* next face */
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

/* -------------------------------------------------------------------- */
        .section .rodata
        .align  16
.Labs64:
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
.Lq1312:        .double 13.0/12.0
.Lq025:         .double 0.25
.Lq05:          .double 0.5
.Lq01:          .double 0.1
.Lq03:          .double 0.3
.Lq06:          .double 0.6
.Lq085:         .double 0.85
.Lq075:         .double 0.75
.Lq1e0:         .double 0.85-0.75
.Lq1e36:        .double 1e-36
.Lq1e99:        .double 1e-99
