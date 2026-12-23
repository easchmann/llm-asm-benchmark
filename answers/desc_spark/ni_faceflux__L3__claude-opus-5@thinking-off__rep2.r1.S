    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

/* ---------------------------------------------------------------
   void ni_faceflux(long n, const double *q, const long *shock,
                    long hybrid, double tiny, double smalldens,
                    double smallpres, double cvisc, double *flux)
   rdi=n rsi=q rdx=shock rcx=hybrid
   xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
   16(%rbp)=flux
   --------------------------------------------------------------- */

/* locals, %rbp-relative */
#define L_N        -8
#define L_Q        -16
#define L_SHOCK    -24
#define L_HYBRID   -32
#define L_FLUX     -40
#define L_TINY     -48
#define L_SMALLD   -56
#define L_SMALLP   -64
#define L_CVISC    -72
#define L_WK       -80
#define L_FACE     -88
#define L_RSPSAVE  -96

#define S_LS      -160      /* 7 doubles: left  face state  */
#define S_RS      -224      /* 7 doubles: right face state  */
#define S_UL      -272      /* 5 doubles */
#define S_UR      -320
#define S_FL      -368
#define S_FR      -416
#define S_CSL     -424
#define S_CSR     -432
#define S_SL      -440
#define S_SR      -448
#define S_QS      -456
#define S_PS      -464
#define S_TMP     -592      /* 16 doubles of scratch */
#define FRAMESZ    640

/* Compute sound speed, conserved vector and physical flux for one side.
   SRC: offset of the 7-double primitive state
   UO : offset of the 5-double conserved vector
   FO : offset of the 5-double physical flux
   CSO: offset of the sound speed                                     */
.macro SIDESTATE SRC, UO, FO, CSO
    movsd   \SRC+0(%rbp), %xmm0      /* rho   */
    movsd   \SRC+8(%rbp), %xmm1      /* u     */
    movsd   \SRC+16(%rbp), %xmm2     /* v     */
    movsd   \SRC+24(%rbp), %xmm3     /* w     */
    movsd   \SRC+32(%rbp), %xmm4     /* p     */
    movsd   \SRC+40(%rbp), %xmm5     /* gamma */
    movsd   \SRC+48(%rbp), %xmm6     /* eint  */
    /* sound speed = sqrt(gamma*p/rho) */
    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm7
    movsd   %xmm7, \CSO(%rbp)
    /* conserved vector */
    movsd   %xmm0, \UO+0(%rbp)
    movapd  %xmm0, %xmm8
    mulsd   %xmm1, %xmm8             /* rho u */
    movsd   %xmm8, \UO+8(%rbp)
    movapd  %xmm0, %xmm9
    mulsd   %xmm2, %xmm9             /* rho v */
    movsd   %xmm9, \UO+16(%rbp)
    movapd  %xmm0, %xmm10
    mulsd   %xmm3, %xmm10            /* rho w */
    movsd   %xmm10, \UO+24(%rbp)
    movapd  %xmm1, %xmm11
    mulsd   %xmm11, %xmm11
    movapd  %xmm2, %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm3, %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11           /* u^2+v^2+w^2 */
    mulsd   CHALF(%rip), %xmm11
    mulsd   %xmm0, %xmm11
    addsd   %xmm6, %xmm11            /* E */
    movsd   %xmm11, \UO+32(%rbp)
    /* physical flux */
    movsd   %xmm8, \FO+0(%rbp)       /* rho u */
    movapd  %xmm8, %xmm13
    mulsd   %xmm1, %xmm13
    addsd   %xmm4, %xmm13            /* rho u^2 + p */
    movsd   %xmm13, \FO+8(%rbp)
    movapd  %xmm9, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, \FO+16(%rbp)
    movapd  %xmm10, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, \FO+24(%rbp)
    movapd  %xmm11, %xmm13
    addsd   %xmm4, %xmm13
    mulsd   %xmm1, %xmm13            /* (E+p) u */
    movsd   %xmm13, \FO+32(%rbp)
.endm

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAMESZ, %rsp

    movq    %rdi, L_N(%rbp)
    movq    %rsi, L_Q(%rbp)
    movq    %rdx, L_SHOCK(%rbp)
    movq    %rcx, L_HYBRID(%rbp)
    movsd   %xmm0, L_TINY(%rbp)
    movsd   %xmm1, L_SMALLD(%rbp)
    movsd   %xmm2, L_SMALLP(%rbp)
    movsd   %xmm3, L_CVISC(%rbp)
    movq    16(%rbp), %rax
    movq    %rax, L_FLUX(%rbp)

    /* work buffer: (n+2) slots of 112 bytes, on the stack */
    movq    %rsp, %rax
    movq    %rax, L_RSPSAVE(%rbp)
    movq    L_N(%rbp), %rax
    addq    $2, %rax
    imulq   $112, %rax, %rax
    addq    $128, %rax
    andq    $-16, %rax
    subq    %rax, %rsp
    movq    %rsp, %rbx
    addq    $63, %rbx
    andq    $-64, %rbx
    movq    %rbx, L_WK(%rbp)

/* =================================================================
   PASS 1 : flattening + reconstruction for cells c = -1 .. n
   slot j = c+1 : [0..48] = right-face state, [56..104] = left-face
   ================================================================= */
    movq    $-1, %r12
P1_LOOP:
    movq    L_N(%rbp), %rax
    cmpq    %rax, %r12
    jg      P1_DONE

    /* r13 = &q[7*(c+3)] */
    movq    %r12, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    addq    L_Q(%rbp), %rax
    movq    %rax, %r13

    /* ---------- flattening coefficient ---------- */
    movsd   88(%r13), %xmm0          /* p(c+1) : 56+32 */
    subsd   -24(%r13), %xmm0         /* p(c-1) : -56+32 */
    andpd   ABSMASK(%rip), %xmm0
    movapd  %xmm0, %xmm4             /* d */

    movsd   144(%r13), %xmm1         /* p(c+2) : 112+32 */
    subsd   -80(%r13), %xmm1         /* p(c-2) : -112+32 */
    andpd   ABSMASK(%rip), %xmm1
    maxsd   C1EM99(%rip), %xmm1
    movapd  %xmm4, %xmm2
    divsd   %xmm1, %xmm2             /* b */

    movsd   40(%r13), %xmm3          /* gamma(c) */
    mulsd   32(%r13), %xmm3          /* gamma*p */
    movapd  %xmm4, %xmm5
    divsd   %xmm3, %xmm5             /* z */

    movsd   CONE(%rip), %xmm15       /* default coefficient 1 */
    movsd   64(%r13), %xmm6          /* u(c+1) : 56+8 */
    movsd   8(%r13), %xmm7           /* u(c) */
    comisd  %xmm6, %xmm7             /* u(c) > u(c+1) ? */
    jbe     P1_FLAT_DONE

    movsd   C085(%rip), %xmm8
    subsd   %xmm2, %xmm8
    divsd   C010(%rip), %xmm8
    xorpd   %xmm9, %xmm9
    maxsd   %xmm9, %xmm8
    minsd   CONE(%rip), %xmm8        /* t1 clamped 0..1 */
    movsd   C075(%rip), %xmm10
    subsd   %xmm5, %xmm10
    divsd   C050(%rip), %xmm10
    minsd   CONE(%rip), %xmm10       /* t2 capped at 1 */
    maxsd   %xmm10, %xmm8
    minsd   CONE(%rip), %xmm8
    movapd  %xmm8, %xmm15
P1_FLAT_DONE:
    movsd   %xmm15, S_TMP+64(%rbp)   /* flattening coeff */

    /* r14 = work slot for j = c+1 */
    movq    %r12, %rax
    incq    %rax
    imulq   $112, %rax, %rax
    addq    L_WK(%rbp), %rax
    movq    %rax, %r14

    /* ---------- reconstruction, variable v = 0..6 ---------- */
    xorq    %r15, %r15
P1_VAR:
    movq    %r15, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %rbx        /* &q[cell c][v] */
    movsd   -112(%rbx), %xmm0        /* s0 */
    movsd   -56(%rbx), %xmm1         /* s1 */
    movsd   0(%rbx), %xmm2           /* s2 */
    movsd   56(%rbx), %xmm3          /* s3 */
    movsd   112(%rbx), %xmm4         /* s4 */

    /* b1 */
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   C13_12(%rip), %xmm5
    movapd  %xmm0, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   CFOUR(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   CTHREE(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   CQUART(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* b1 */

    /* b2 */
    movapd  %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   C13_12(%rip), %xmm6
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   CQUART(%rip), %xmm7
    addsd   %xmm7, %xmm6             /* b2 */

    /* b3 */
    movapd  %xmm2, %xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   C13_12(%rip), %xmm7
    movapd  %xmm2, %xmm8
    mulsd   CTHREE(%rip), %xmm8
    movapd  %xmm3, %xmm9
    mulsd   CFOUR(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   CQUART(%rip), %xmm8
    addsd   %xmm8, %xmm7             /* b3 */

    /* tau = |b1 - b3| */
    movapd  %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   ABSMASK(%rip), %xmm8

    /* c1, c2, c3 */
    addsd   CEPS36(%rip), %xmm5
    movapd  %xmm8, %xmm10
    divsd   %xmm5, %xmm10
    addsd   CONE(%rip), %xmm10       /* c1 */
    addsd   CEPS36(%rip), %xmm6
    movapd  %xmm8, %xmm11
    divsd   %xmm6, %xmm11
    addsd   CONE(%rip), %xmm11       /* c2 */
    addsd   CEPS36(%rip), %xmm7
    movapd  %xmm8, %xmm12
    divsd   %xmm7, %xmm12
    addsd   CONE(%rip), %xmm12       /* c3 */

    /* candidate polynomials, stored in scratch */
    /* pr1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movapd  %xmm0, %xmm13
    addsd   %xmm13, %xmm13
    movapd  %xmm1, %xmm14
    mulsd   CSEVEN(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movapd  %xmm2, %xmm14
    mulsd   CELEVEN(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   CSIXTH(%rip), %xmm13
    movsd   %xmm13, S_TMP+0(%rbp)
    /* pr2 = (-s1 + 5 s2 + 2 s3)/6 */
    movapd  %xmm2, %xmm13
    mulsd   CFIVE(%rip), %xmm13
    subsd   %xmm1, %xmm13
    movapd  %xmm3, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   CSIXTH(%rip), %xmm13
    movsd   %xmm13, S_TMP+8(%rbp)
    /* pr3 = (2 s2 + 5 s3 - s4)/6 */
    movapd  %xmm2, %xmm13
    addsd   %xmm13, %xmm13
    movapd  %xmm3, %xmm14
    mulsd   CFIVE(%rip), %xmm14
    addsd   %xmm14, %xmm13
    subsd   %xmm4, %xmm13
    mulsd   CSIXTH(%rip), %xmm13
    movsd   %xmm13, S_TMP+16(%rbp)
    /* pl1 = (-s0 + 5 s1 + 2 s2)/6 */
    movapd  %xmm1, %xmm13
    mulsd   CFIVE(%rip), %xmm13
    subsd   %xmm0, %xmm13
    movapd  %xmm2, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   CSIXTH(%rip), %xmm13
    movsd   %xmm13, S_TMP+24(%rbp)
    /* pl2 = (2 s1 + 5 s2 - s3)/6 */
    movapd  %xmm1, %xmm13
    addsd   %xmm13, %xmm13
    movapd  %xmm2, %xmm14
    mulsd   CFIVE(%rip), %xmm14
    addsd   %xmm14, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   CSIXTH(%rip), %xmm13
    movsd   %xmm13, S_TMP+32(%rbp)
    /* pl3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movapd  %xmm2, %xmm13
    mulsd   CELEVEN(%rip), %xmm13
    movapd  %xmm3, %xmm14
    mulsd   CSEVEN(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movapd  %xmm4, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   CSIXTH(%rip), %xmm13
    movsd   %xmm13, S_TMP+40(%rbp)

    /* right-face value: weights 0.1 c1, 0.6 c2, 0.3 c3 */
    movapd  %xmm10, %xmm13
    mulsd   C01(%rip), %xmm13
    movapd  %xmm11, %xmm14
    mulsd   C06(%rip), %xmm14
    movapd  %xmm12, %xmm9
    mulsd   C03(%rip), %xmm9
    movapd  %xmm13, %xmm8
    addsd   %xmm14, %xmm8
    addsd   %xmm9, %xmm8             /* sum of weights */
    mulsd   S_TMP+0(%rbp), %xmm13
    mulsd   S_TMP+8(%rbp), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   S_TMP+16(%rbp), %xmm9
    addsd   %xmm9, %xmm13
    divsd   %xmm8, %xmm13
    movsd   %xmm13, S_TMP+48(%rbp)   /* right value */

    /* left-face value: weights 0.3 c1, 0.6 c2, 0.1 c3 */
    movapd  %xmm10, %xmm13
    mulsd   C03(%rip), %xmm13
    movapd  %xmm11, %xmm14
    mulsd   C06(%rip), %xmm14
    movapd  %xmm12, %xmm9
    mulsd   C01(%rip), %xmm9
    movapd  %xmm13, %xmm8
    addsd   %xmm14, %xmm8
    addsd   %xmm9, %xmm8
    mulsd   S_TMP+24(%rbp), %xmm13
    mulsd   S_TMP+32(%rbp), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   S_TMP+40(%rbp), %xmm9
    addsd   %xmm9, %xmm13
    divsd   %xmm8, %xmm13
    movapd  %xmm13, %xmm1            /* left value */
    movsd   S_TMP+48(%rbp), %xmm0    /* right value */

    /* mix with flattening: val = f*val + (1-f)*s2 */
    movsd   S_TMP+64(%rbp), %xmm10   /* f */
    movsd   CONE(%rip), %xmm11
    subsd   %xmm10, %xmm11
    movapd  %xmm2, %xmm12
    mulsd   %xmm11, %xmm12           /* (1-f)*s2 */
    mulsd   %xmm10, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm10, %xmm1
    addsd   %xmm12, %xmm1

    /* if (right - s2)*(s2 - left) <= 0 -> both = s2 */
    movapd  %xmm0, %xmm13
    subsd   %xmm2, %xmm13
    movapd  %xmm2, %xmm14
    subsd   %xmm1, %xmm14
    mulsd   %xmm14, %xmm13
    xorpd   %xmm15, %xmm15
    comisd  %xmm13, %xmm15           /* 0 >= prod (or unordered) ? */
    jb      P1_KEEP
    movapd  %xmm2, %xmm0
    movapd  %xmm2, %xmm1
P1_KEEP:
    movq    %r15, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%r14,%rax)       /* right state */
    movsd   %xmm1, 56(%r14,%rax)     /* left  state */

    incq    %r15
    cmpq    $7, %r15
    jl      P1_VAR

    /* floors: density >= smalldens, pressure >= smallpres */
    movsd   L_SMALLD(%rbp), %xmm0
    movsd   0(%r14), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r14)
    movsd   56(%r14), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 56(%r14)
    movsd   L_SMALLP(%rbp), %xmm0
    movsd   32(%r14), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r14)
    movsd   88(%r14), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 88(%r14)

    incq    %r12
    jmp     P1_LOOP
P1_DONE:

/* =================================================================
   PASS 2 : Riemann solver + viscosity, faces f = 0 .. n
   ================================================================= */
    xorq    %r12, %r12
P2_LOOP:
    movq    L_N(%rbp), %rax
    cmpq    %rax, %r12
    jg      P2_DONE
    movq    %r12, L_FACE(%rbp)

    /* left state: right-face state of cell f-1 -> slot f, offset 0 */
    movq    %r12, %rax
    imulq   $112, %rax, %rax
    addq    L_WK(%rbp), %rax
    movq    %rax, %r13
    /* right state: left-face state of cell f -> slot f+1, offset 56 */
    movq    %r12, %rax
    incq    %rax
    imulq   $112, %rax, %rax
    addq    L_WK(%rbp), %rax
    addq    $56, %rax
    movq    %rax, %r14
    /* output: &flux[5*f] */
    movq    %r12, %rax
    imulq   $40, %rax, %rax
    addq    L_FLUX(%rbp), %rax
    movq    %rax, %r15

    /* copy both states into fixed scratch slots */
    xorq    %rcx, %rcx
P2_COPY:
    movq    %rcx, %rax
    shlq    $3, %rax
    leaq    S_LS(%rbp), %rdx
    movsd   (%r13,%rax), %xmm0
    movsd   %xmm0, (%rdx,%rax)
    leaq    S_RS(%rbp), %rdx
    movsd   (%r14,%rax), %xmm0
    movsd   %xmm0, (%rdx,%rax)
    incq    %rcx
    cmpq    $7, %rcx
    jl      P2_COPY

    /* tiny test: min(rhoL,rhoR,pL,pR) < tiny -> zero flux */
    movsd   S_LS+0(%rbp), %xmm0
    minsd   S_RS+0(%rbp), %xmm0
    minsd   S_LS+32(%rbp), %xmm0
    minsd   S_RS+32(%rbp), %xmm0
    movsd   L_TINY(%rbp), %xmm1
    comisd  %xmm0, %xmm1             /* tiny > min ? */
    jbe     P2_SOLVE

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    jmp     P2_VISC

P2_SOLVE:
    SIDESTATE S_LS, S_UL, S_FL, S_CSL
    SIDESTATE S_RS, S_UR, S_FR, S_CSR

    /* SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
    movsd   S_LS+8(%rbp), %xmm0
    subsd   S_CSL(%rbp), %xmm0
    movsd   S_RS+8(%rbp), %xmm1
    subsd   S_CSR(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, S_SL(%rbp)
    movsd   S_LS+8(%rbp), %xmm0
    addsd   S_CSL(%rbp), %xmm0
    movsd   S_RS+8(%rbp), %xmm1
    addsd   S_CSR(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_SR(%rbp)

    /* pick HLL (hybrid && shock) or HLLC */
    movq    L_HYBRID(%rbp), %rax
    testq   %rax, %rax
    je      P2_HLLC
    movq    L_SHOCK(%rbp), %rax
    movq    L_FACE(%rbp), %rcx
    movq    (%rax,%rcx,8), %rdx      /* shock[f]   = cell f-1 */
    orq     8(%rax,%rcx,8), %rdx     /* shock[f+1] = cell f   */
    je      P2_HLLC

/* ----- HLL (shock-detected, hybrid on) ----- */
    xorpd   %xmm2, %xmm2
    movsd   S_SL(%rbp), %xmm0
    comisd  %xmm2, %xmm0
    ja      P2_TAKE_FL               /* SL > 0 */
    movsd   S_SR(%rbp), %xmm0
    comisd  %xmm2, %xmm0
    jb      P2_TAKE_FR               /* SR < 0 */

    movsd   S_SR(%rbp), %xmm6
    movsd   S_SL(%rbp), %xmm7
    movapd  %xmm6, %xmm8
    mulsd   %xmm7, %xmm8             /* SR*SL */
    movapd  %xmm6, %xmm9
    subsd   %xmm7, %xmm9             /* SR-SL */
    xorq    %rcx, %rcx
P2_HLL_K:
    movq    %rcx, %rax
    shlq    $3, %rax
    leaq    S_FL(%rbp), %rdx
    movsd   (%rdx,%rax), %xmm0
    mulsd   %xmm6, %xmm0
    leaq    S_FR(%rbp), %rdx
    movsd   (%rdx,%rax), %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    leaq    S_UR(%rbp), %rdx
    movsd   (%rdx,%rax), %xmm1
    leaq    S_UL(%rbp), %rdx
    subsd   (%rdx,%rax), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, (%r15,%rax)
    incq    %rcx
    cmpq    $5, %rcx
    jl      P2_HLL_K
    jmp     P2_VISC

P2_TAKE_FL:
    xorq    %rcx, %rcx
P2_TFL_K:
    movq    %rcx, %rax
    shlq    $3, %rax
    leaq    S_FL(%rbp), %rdx
    movsd   (%rdx,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    incq    %rcx
    cmpq    $5, %rcx
    jl      P2_TFL_K
    jmp     P2_VISC

P2_TAKE_FR:
    xorq    %rcx, %rcx
P2_TFR_K:
    movq    %rcx, %rax
    shlq    $3, %rax
    leaq    S_FR(%rbp), %rdx
    movsd   (%rdx,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    incq    %rcx
    cmpq    $5, %rcx
    jl      P2_TFR_K
    jmp     P2_VISC

/* ----- HLLC ----- */
P2_HLLC:
    xorpd   %xmm2, %xmm2
    movsd   S_SL(%rbp), %xmm0
    comisd  %xmm2, %xmm0
    jae     P2_TAKE_FL               /* SL >= 0 */
    movsd   S_SR(%rbp), %xmm0
    comisd  %xmm2, %xmm0
    jb      P2_TAKE_FR               /* SR < 0 */

    /* mL, mR */
    movsd   S_SL(%rbp), %xmm0
    subsd   S_LS+8(%rbp), %xmm0
    mulsd   S_LS+0(%rbp), %xmm0      /* mL */
    movsd   S_SR(%rbp), %xmm1
    subsd   S_RS+8(%rbp), %xmm1
    mulsd   S_RS+0(%rbp), %xmm1      /* mR */

    /* qs = (mR uR - mL uL + pL - pR)/(mR - mL) */
    movapd  %xmm1, %xmm3
    mulsd   S_RS+8(%rbp), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   S_LS+8(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    addsd   S_LS+32(%rbp), %xmm3
    subsd   S_RS+32(%rbp), %xmm3
    movapd  %xmm1, %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm5, %xmm3             /* qs */
    movsd   %xmm3, S_QS(%rbp)

    /* ps = mL (qs - uL) + pL */
    movapd  %xmm3, %xmm6
    subsd   S_LS+8(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   S_LS+32(%rbp), %xmm6
    movsd   %xmm6, S_PS(%rbp)

    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm3             /* qs >= 0 ? */
    jae     P2_STAR_LEFT
    movsd   S_SR(%rbp), %xmm15
    leaq    S_RS(%rbp), %r8
    leaq    S_UR(%rbp), %r9
    leaq    S_FR(%rbp), %r10
    jmp     P2_STAR
P2_STAR_LEFT:
    movsd   S_SL(%rbp), %xmm15
    leaq    S_LS(%rbp), %r8
    leaq    S_UL(%rbp), %r9
    leaq    S_FL(%rbp), %r10

P2_STAR:
    /* k = S - u, d = S - qs, r = k/d */
    movapd  %xmm15, %xmm0
    subsd   8(%r8), %xmm0            /* k */
    movapd  %xmm15, %xmm1
    subsd   S_QS(%rbp), %xmm1        /* d */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2             /* k/d */

    movsd   0(%r8), %xmm3            /* rho */
    movapd  %xmm3, %xmm4
    mulsd   %xmm2, %xmm4             /* rho* */
    movsd   S_QS(%rbp), %xmm5

    movsd   %xmm4, S_TMP+0(%rbp)
    movapd  %xmm4, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, S_TMP+8(%rbp)
    movsd   16(%r8), %xmm6
    mulsd   %xmm3, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, S_TMP+16(%rbp)
    movsd   24(%r8), %xmm6
    mulsd   %xmm3, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, S_TMP+24(%rbp)
    /* (E k + ps qs - p u)/d */
    movsd   32(%r9), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   S_PS(%rbp), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6
    movsd   32(%r8), %xmm7
    mulsd   8(%r8), %xmm7
    subsd   %xmm7, %xmm6
    divsd   %xmm1, %xmm6
    movsd   %xmm6, S_TMP+32(%rbp)

    xorq    %rcx, %rcx
P2_STAR_K:
    movq    %rcx, %rax
    shlq    $3, %rax
    leaq    S_TMP(%rbp), %rdx
    movsd   (%rdx,%rax), %xmm0
    subsd   (%r9,%rax), %xmm0
    mulsd   %xmm15, %xmm0
    addsd   (%r10,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    incq    %rcx
    cmpq    $5, %rcx
    jl      P2_STAR_K

/* ----- artificial viscosity ----- */
P2_VISC:
    movsd   L_CVISC(%rbp), %xmm15
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm15
    je      P2_NEXT

    /* cell A = f-1, cell B = f */
    movq    L_FACE(%rbp), %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    L_Q(%rbp), %rax
    movq    %rax, %r13               /* A */
    leaq    56(%rax), %r14           /* B */

    /* nu = cvisc * max(uA - uB, 0) */
    movsd   8(%r13), %xmm0
    subsd   8(%r14), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, S_TMP+88(%rbp)

    /* conserved of A -> S_TMP+0 .. +32 */
    movsd   0(%r13), %xmm1
    movsd   8(%r13), %xmm2
    movsd   16(%r13), %xmm3
    movsd   24(%r13), %xmm4
    movsd   48(%r13), %xmm5
    movsd   %xmm1, S_TMP+0(%rbp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, S_TMP+8(%rbp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, S_TMP+16(%rbp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, S_TMP+24(%rbp)
    movapd  %xmm2, %xmm7
    mulsd   %xmm7, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   CHALF(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, S_TMP+32(%rbp)

    /* conserved of B -> S_TMP+40 .. +72 */
    movsd   0(%r14), %xmm1
    movsd   8(%r14), %xmm2
    movsd   16(%r14), %xmm3
    movsd   24(%r14), %xmm4
    movsd   48(%r14), %xmm5
    movsd   %xmm1, S_TMP+40(%rbp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, S_TMP+48(%rbp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, S_TMP+56(%rbp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, S_TMP+64(%rbp)
    movapd  %xmm2, %xmm7
    mulsd   %xmm7, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   CHALF(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, S_TMP+72(%rbp)

    movsd   S_TMP+88(%rbp), %xmm15
    xorq    %rcx, %rcx
P2_VISC_K:
    movq    %rcx, %rax
    shlq    $3, %rax
    leaq    S_TMP(%rbp), %rdx
    movsd   (%rdx,%rax), %xmm0
    subsd   40(%rdx,%rax), %xmm0
    mulsd   %xmm15, %xmm0
    addsd   (%r15,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    incq    %rcx
    cmpq    $5, %rcx
    jl      P2_VISC_K

P2_NEXT:
    incq    %r12
    jmp     P2_LOOP
P2_DONE:

    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size ni_faceflux,.-ni_faceflux

    .section .rodata
    .align 16
ABSMASK:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
CONE:    .double 1.0
CHALF:   .double 0.5
CQUART:  .double 0.25
CTHREE:  .double 3.0
CFOUR:   .double 4.0
CFIVE:   .double 5.0
CSEVEN:  .double 7.0
CELEVEN: .double 11.0
CSIXTH:  .double 0.1666666666666666666666666666666667
C13_12:  .double 1.0833333333333333333333333333333333
CEPS36:  .double 1e-36
C1EM99:  .double 1e-99
C085:    .double 0.85
C075:    .double 0.75
C010:    .double 0.10
C050:    .double 0.50
C01:     .double 0.1
C03:     .double 0.3
C06:     .double 0.6
    .section .note.GNU-stack,"",@progbits
