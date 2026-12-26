/* spark_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres, double cvisc,
 *                     double *flux)
 * x86-64 System V, SSE2/AVX (no AVX-512), GNU as, AT&T syntax.
 */

/* ---------------- stack frame layout (offsets from %rsp) ---------------- */
.equ O_TINY,  0
.equ O_SDENS, 8
.equ O_SPRES, 16
.equ O_CVISC, 24
.equ O_F0,    32          /* flat(c-1) */
.equ O_F1,    40          /* flat(c)   */
.equ O_F2,    48          /* flat(c+1) */
.equ O_PR,    56          /* right face state of cell c-1 : 7 doubles */
.equ O_CL,    112         /* left  face state of cell c   : 7 doubles */
.equ O_CR,    168         /* right face state of cell c   : 7 doubles */
.equ O_ULA,   224         /* conserved left  : 5 doubles */
.equ O_FLA,   264         /* flux      left  : 5 doubles */
.equ O_URA,   304         /* conserved right : 5 doubles */
.equ O_FRA,   344         /* flux      right : 5 doubles */
.equ O_SL,    384
.equ O_SR,    392
.equ O_QS,    400
.equ O_PS,    408
.equ O_HYB,   416
.equ O_W,     424         /* flattening coefficient of cell c */
.equ O_RGT,   432
.equ O_AL,    440
.equ O_AR,    448
.equ FRAME,   488

/* ---------------- flattening value for cell j ---------------- */
/* input : \jreg = j (signed)   output : %xmm14
 * clobbers %rax, %xmm4-%xmm12, %xmm14 */
.macro FLAT jreg
    lea     4(\jreg), %rax
    lea     (%rax,%rax,6), %rax
    shl     $3, %rax
    add     %r12, %rax                      /* &q[cell j, var 0] */
    vmovsd  88(%rax), %xmm4                 /* p[j+1] */
    vsubsd  -24(%rax), %xmm4, %xmm4         /* - p[j-1] */
    vandpd  .LC_ABS(%rip), %xmm4, %xmm4     /* d */
    vmovsd  144(%rax), %xmm5                /* p[j+2] */
    vsubsd  -80(%rax), %xmm5, %xmm5         /* - p[j-2] */
    vandpd  .LC_ABS(%rip), %xmm5, %xmm5
    vmaxsd  .LC_T99(%rip), %xmm5, %xmm5     /* max(.,1e-99) */
    vdivsd  %xmm5, %xmm4, %xmm6             /* beta */
    vmovsd  40(%rax), %xmm7                 /* gamma[j] */
    vmulsd  32(%rax), %xmm7, %xmm7          /* gamma*p */
    vdivsd  %xmm7, %xmm4, %xmm7             /* z */
    vmovsd  .LC_ONE(%rip), %xmm14           /* default 1.0 */
    vmovsd  64(%rax), %xmm8                 /* u[j+1] */
    vcomisd -48(%rax), %xmm8                /* cmp u[j+1] , u[j-1] */
    jnb     9f
    vmovsd  .LC_085(%rip), %xmm10
    vsubsd  %xmm6, %xmm10, %xmm10           /* 0.85 - beta */
    vdivsd  .LC_D1(%rip), %xmm10, %xmm10    /* / (0.85-0.75) */
    vxorpd  %xmm11, %xmm11, %xmm11
    vmaxsd  %xmm11, %xmm10, %xmm10
    vminsd  .LC_ONE(%rip), %xmm10, %xmm10   /* clamp 0..1 */
    vmovsd  .LC_075(%rip), %xmm12
    vsubsd  %xmm7, %xmm12, %xmm12           /* 0.75 - z */
    vaddsd  %xmm12, %xmm12, %xmm12          /* / 0.5 */
    vminsd  .LC_ONE(%rip), %xmm12, %xmm12   /* cap at 1 */
    vmaxsd  %xmm12, %xmm10, %xmm14
9:
.endm

/* ---------------- conserved + physical flux of one state ---------------- */
/* \src : 7-double primitive state ; \U,\F : 5-double outputs ; \as : sound speed slot
 * clobbers %xmm0-%xmm13 */
.macro MKSTATE src, U, F, as
    vmovsd  \src+0(%rsp), %xmm0             /* rho   */
    vmovsd  \src+8(%rsp), %xmm1             /* u     */
    vmovsd  \src+16(%rsp), %xmm2            /* v     */
    vmovsd  \src+24(%rsp), %xmm3            /* w     */
    vmovsd  \src+32(%rsp), %xmm4            /* p     */
    vmovsd  \src+40(%rsp), %xmm5            /* gamma */
    vmovsd  \src+48(%rsp), %xmm6            /* eint  */
    vmulsd  %xmm4, %xmm5, %xmm7
    vdivsd  %xmm0, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7             /* a = sqrt(g p / rho) */
    vmovsd  %xmm7, \as(%rsp)
    vmulsd  %xmm1, %xmm1, %xmm8
    vmulsd  %xmm2, %xmm2, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm3, %xmm3, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8             /* u^2+v^2+w^2 */
    vmulsd  .LC_05(%rip), %xmm0, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9             /* E */
    vmovsd  %xmm0, \U+0(%rsp)
    vmulsd  %xmm1, %xmm0, %xmm10            /* m = rho u */
    vmovsd  %xmm10, \U+8(%rsp)
    vmulsd  %xmm2, %xmm0, %xmm11
    vmovsd  %xmm11, \U+16(%rsp)
    vmulsd  %xmm3, %xmm0, %xmm12
    vmovsd  %xmm12, \U+24(%rsp)
    vmovsd  %xmm9, \U+32(%rsp)
    vmovsd  %xmm10, \F+0(%rsp)
    vmulsd  %xmm1, %xmm10, %xmm13
    vaddsd  %xmm4, %xmm13, %xmm13
    vmovsd  %xmm13, \F+8(%rsp)
    vmulsd  %xmm2, %xmm10, %xmm13
    vmovsd  %xmm13, \F+16(%rsp)
    vmulsd  %xmm3, %xmm10, %xmm13
    vmovsd  %xmm13, \F+24(%rsp)
    vaddsd  %xmm4, %xmm9, %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vmovsd  %xmm13, \F+32(%rsp)
.endm

    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function
spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAME, %rsp

    mov     %rsi, %r12                      /* q     */
    mov     %r8,  %r13                      /* flux  */
    mov     %rdx, %r14                      /* shock */
    mov     %rdi, %r15                      /* n     */
    mov     %rcx, O_HYB(%rsp)
    vmovsd  %xmm0, O_TINY(%rsp)
    vmovsd  %xmm1, O_SDENS(%rsp)
    vmovsd  %xmm2, O_SPRES(%rsp)
    vmovsd  %xmm3, O_CVISC(%rsp)

    /* prime the flattening pipeline: flat(-2), flat(-1) */
    mov     $-2, %rcx
    FLAT    %rcx
    vmovsd  %xmm14, O_F0(%rsp)
    mov     $-1, %rcx
    FLAT    %rcx
    vmovsd  %xmm14, O_F1(%rsp)

    mov     $-1, %rbx                       /* c = -1 */

/* ======================= loop over cells c = -1 .. n ======================= */
.Lcell:
    lea     1(%rbx), %rcx
    FLAT    %rcx
    vmovsd  %xmm14, O_F2(%rsp)

    vmovsd  O_F0(%rsp), %xmm0
    vminsd  O_F1(%rsp), %xmm0, %xmm0
    vminsd  O_F2(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, O_W(%rsp)                /* W = min of three */

    /* ---------------- reconstruction, 7 variables ---------------- */
    lea     4(%rbx), %rax
    lea     (%rax,%rax,6), %rax
    shl     $3, %rax
    add     %r12, %rax
    mov     %rax, %r9                       /* &q[cell c, var 0] */
    xor     %r10d, %r10d
.Lvar:
    lea     (%r9,%r10), %rax
    vmovsd  -112(%rax), %xmm0               /* s0 */
    vmovsd  -56(%rax), %xmm1                /* s1 */
    vmovsd  (%rax), %xmm2                   /* s2 */
    vmovsd  56(%rax), %xmm3                 /* s3 */
    vmovsd  112(%rax), %xmm4                /* s4 */

    /* b1 */
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vmulsd  .LC_4(%rip), %xmm1, %xmm7
    vsubsd  %xmm7, %xmm0, %xmm7
    vmulsd  .LC_3(%rip), %xmm2, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_1312(%rip), %xmm6, %xmm6
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_025(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm9
    /* b2 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_1312(%rip), %xmm6, %xmm6
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_025(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm10
    /* b3 */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmulsd  .LC_3(%rip), %xmm2, %xmm7
    vmulsd  .LC_4(%rip), %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_1312(%rip), %xmm6, %xmm6
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_025(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm11
    /* tau and c_k */
    vsubsd  %xmm11, %xmm9, %xmm12
    vandpd  .LC_ABS(%rip), %xmm12, %xmm12
    vmovsd  .LC_E36(%rip), %xmm13
    vaddsd  %xmm13, %xmm9, %xmm5
    vdivsd  %xmm5, %xmm12, %xmm5
    vaddsd  .LC_ONE(%rip), %xmm5, %xmm9     /* c1 */
    vaddsd  %xmm13, %xmm10, %xmm5
    vdivsd  %xmm5, %xmm12, %xmm5
    vaddsd  .LC_ONE(%rip), %xmm5, %xmm10    /* c2 */
    vaddsd  %xmm13, %xmm11, %xmm5
    vdivsd  %xmm5, %xmm12, %xmm5
    vaddsd  .LC_ONE(%rip), %xmm5, %xmm11    /* c3 */

    /* right face value */
    vaddsd  %xmm0, %xmm0, %xmm5
    vmulsd  .LC_7(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LC_11(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC_6(%rip), %xmm5, %xmm5       /* p1 */
    vmulsd  .LC_5(%rip), %xmm2, %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vdivsd  .LC_6(%rip), %xmm6, %xmm6       /* p2 */
    vaddsd  %xmm2, %xmm2, %xmm7
    vmulsd  .LC_5(%rip), %xmm3, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7
    vdivsd  .LC_6(%rip), %xmm7, %xmm7       /* p3 */
    vmulsd  .LC_01(%rip), %xmm9, %xmm8
    vmulsd  .LC_06(%rip), %xmm10, %xmm13
    vmulsd  .LC_03(%rip), %xmm11, %xmm14
    vmulsd  %xmm8, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm13, %xmm8, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15
    vdivsd  %xmm15, %xmm5, %xmm5
    vmovsd  %xmm5, O_RGT(%rsp)

    /* left face value */
    vmulsd  .LC_5(%rip), %xmm1, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  .LC_6(%rip), %xmm5, %xmm5       /* m1 */
    vaddsd  %xmm1, %xmm1, %xmm6
    vmulsd  .LC_5(%rip), %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vdivsd  .LC_6(%rip), %xmm6, %xmm6       /* m2 */
    vmulsd  .LC_11(%rip), %xmm2, %xmm7
    vmulsd  .LC_7(%rip), %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  .LC_6(%rip), %xmm7, %xmm7       /* m3 */
    vmulsd  .LC_03(%rip), %xmm9, %xmm8
    vmulsd  .LC_06(%rip), %xmm10, %xmm13
    vmulsd  .LC_01(%rip), %xmm11, %xmm14
    vmulsd  %xmm8, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm13, %xmm8, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15
    vdivsd  %xmm15, %xmm5, %xmm5

    /* blend with cell value, monotonicity check */
    vmovsd  O_W(%rsp), %xmm13
    vmovsd  .LC_ONE(%rip), %xmm14
    vsubsd  %xmm13, %xmm14, %xmm14
    vmulsd  %xmm14, %xmm2, %xmm15           /* (1-W)*s2 */
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm15, %xmm5, %xmm5            /* left  */
    vmovsd  O_RGT(%rsp), %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6
    vaddsd  %xmm15, %xmm6, %xmm6            /* right */
    vsubsd  %xmm2, %xmm6, %xmm7
    vsubsd  %xmm5, %xmm2, %xmm8
    vmulsd  %xmm8, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8
    vcomisd %xmm8, %xmm7
    ja      8f
    vmovapd %xmm2, %xmm5
    vmovapd %xmm2, %xmm6
8:
    vmovsd  %xmm5, O_CL(%rsp,%r10)
    vmovsd  %xmm6, O_CR(%rsp,%r10)
    add     $8, %r10
    cmp     $56, %r10
    jne     .Lvar

    /* floors on density and pressure */
    vmovsd  O_SDENS(%rsp), %xmm0
    vmovsd  O_CL(%rsp), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, O_CL(%rsp)
    vmovsd  O_CR(%rsp), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, O_CR(%rsp)
    vmovsd  O_SPRES(%rsp), %xmm0
    vmovsd  O_CL+32(%rsp), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, O_CL+32(%rsp)
    vmovsd  O_CR+32(%rsp), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, O_CR+32(%rsp)

    test    %rbx, %rbx
    js      .Lnext                          /* cell -1: no face yet */

    /* ---------------- face f = c ---------------- */
    lea     (%rbx,%rbx,4), %rax
    shl     $3, %rax
    lea     (%r13,%rax), %r11               /* &flux[5f] */

    vmovsd  O_TINY(%rsp), %xmm15
    vxorpd  %xmm14, %xmm14, %xmm14
    vmovsd  O_PR(%rsp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     7f
    vcomisd %xmm15, %xmm0
    jb      .Lzero
7:
    vmovsd  O_PR+32(%rsp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     7f
    vcomisd %xmm15, %xmm0
    jb      .Lzero
7:
    vmovsd  O_CL(%rsp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     7f
    vcomisd %xmm15, %xmm0
    jb      .Lzero
7:
    vmovsd  O_CL+32(%rsp), %xmm0
    vcomisd %xmm14, %xmm0
    jbe     7f
    vcomisd %xmm15, %xmm0
    jb      .Lzero
7:
    MKSTATE O_PR, O_ULA, O_FLA, O_AL
    MKSTATE O_CL, O_URA, O_FRA, O_AR

    vmovsd  O_PR+8(%rsp), %xmm0             /* uL */
    vmovsd  O_AL(%rsp), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm2
    vaddsd  %xmm1, %xmm0, %xmm3
    vmovsd  O_CL+8(%rsp), %xmm4             /* uR */
    vmovsd  O_AR(%rsp), %xmm5
    vsubsd  %xmm5, %xmm4, %xmm6
    vaddsd  %xmm5, %xmm4, %xmm7
    vminsd  %xmm6, %xmm2, %xmm2             /* SL */
    vmaxsd  %xmm7, %xmm3, %xmm3             /* SR */
    vxorpd  %xmm8, %xmm8, %xmm8

    cmpq    $0, O_HYB(%rsp)
    je      .Lhllc
    mov     (%r14,%rbx,8), %rax             /* shock[f]   (cell f-1) */
    or      8(%r14,%rbx,8), %rax            /* shock[f+1] (cell f)   */
    jz      .Lhllc

    /* -------- HLL -------- */
    vcomisd %xmm8, %xmm2
    ja      .LcpFL
    vcomisd %xmm8, %xmm3
    jb      .LcpFR
    vsubsd  %xmm2, %xmm3, %xmm9             /* SR-SL */
    vmulsd  %xmm3, %xmm2, %xmm10            /* SR*SL */
    xor     %eax, %eax
.Lhllp:
    vmovsd  O_FLA(%rsp,%rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  O_FRA(%rsp,%rax), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmovsd  O_URA(%rsp,%rax), %xmm6
    vsubsd  O_ULA(%rsp,%rax), %xmm6, %xmm6
    vmulsd  %xmm10, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vdivsd  %xmm9, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax)
    add     $8, %rax
    cmp     $40, %rax
    jne     .Lhllp
    jmp     .Lvisc

    /* -------- HLLC -------- */
.Lhllc:
    vcomisd %xmm8, %xmm2
    jae     .LcpFL
    vmovsd  O_PR(%rsp), %xmm4               /* rhoL */
    vmovsd  O_PR+8(%rsp), %xmm5             /* uL   */
    vmovsd  O_CL(%rsp), %xmm6               /* rhoR */
    vmovsd  O_CL+8(%rsp), %xmm7             /* uR   */
    vsubsd  %xmm7, %xmm3, %xmm9             /* SR-uR */
    vsubsd  %xmm5, %xmm2, %xmm10            /* SL-uL */
    vmulsd  %xmm9, %xmm6, %xmm11            /* rhoR(SR-uR) */
    vmulsd  %xmm10, %xmm4, %xmm12           /* rhoL(SL-uL) */
    vsubsd  %xmm12, %xmm11, %xmm13          /* denom */
    vmovsd  O_URA+8(%rsp), %xmm14
    vmulsd  %xmm9, %xmm14, %xmm14
    vmovsd  O_ULA+8(%rsp), %xmm15
    vmulsd  %xmm10, %xmm15, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vaddsd  O_PR+32(%rsp), %xmm14, %xmm14
    vsubsd  O_CL+32(%rsp), %xmm14, %xmm14
    vdivsd  %xmm13, %xmm14, %xmm14          /* qs */
    vmovsd  %xmm14, O_QS(%rsp)
    vsubsd  %xmm5, %xmm14, %xmm15
    vmulsd  %xmm15, %xmm12, %xmm15
    vaddsd  O_PR+32(%rsp), %xmm15, %xmm15   /* ps */
    vmovsd  %xmm15, O_PS(%rsp)
    vcomisd %xmm8, %xmm14
    jae     .LstarL
    vcomisd %xmm8, %xmm3
    jae     .LstarR
    jmp     .LcpFR
.LstarL:
    lea     O_PR(%rsp), %r9
    lea     O_ULA(%rsp), %r10
    lea     O_FLA(%rsp), %rdi
    vmovapd %xmm2, %xmm0
    jmp     .Lstar
.LstarR:
    lea     O_CL(%rsp), %r9
    lea     O_URA(%rsp), %r10
    lea     O_FRA(%rsp), %rdi
    vmovapd %xmm3, %xmm0
.Lstar:
    vmovsd  O_QS(%rsp), %xmm1               /* qs */
    vmovsd  O_PS(%rsp), %xmm2               /* ps */
    vsubsd  %xmm1, %xmm0, %xmm3             /* S-qs */
    vmovsd  8(%r9), %xmm4                   /* u */
    vsubsd  %xmm4, %xmm0, %xmm5
    vdivsd  %xmm3, %xmm5, %xmm5             /* r */
    vmovsd  (%r9), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6             /* rho r      */
    vmulsd  %xmm1, %xmm6, %xmm7             /* rho r qs   */
    vmovsd  16(%r10), %xmm8
    vmulsd  %xmm5, %xmm8, %xmm8             /* rho v r    */
    vmovsd  24(%r10), %xmm9
    vmulsd  %xmm5, %xmm9, %xmm9             /* rho w r    */
    vmovsd  32(%r10), %xmm10
    vmulsd  %xmm5, %xmm10, %xmm10           /* E r        */
    vmulsd  %xmm1, %xmm2, %xmm11
    vmovsd  32(%r9), %xmm12
    vmulsd  %xmm4, %xmm12, %xmm12
    vsubsd  %xmm12, %xmm11, %xmm11
    vdivsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vsubsd  (%r10), %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  (%rdi), %xmm6, %xmm6
    vmovsd  %xmm6, (%r11)
    vsubsd  8(%r10), %xmm7, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  8(%rdi), %xmm7, %xmm7
    vmovsd  %xmm7, 8(%r11)
    vsubsd  16(%r10), %xmm8, %xmm8
    vmulsd  %xmm0, %xmm8, %xmm8
    vaddsd  16(%rdi), %xmm8, %xmm8
    vmovsd  %xmm8, 16(%r11)
    vsubsd  24(%r10), %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vaddsd  24(%rdi), %xmm9, %xmm9
    vmovsd  %xmm9, 24(%r11)
    vsubsd  32(%r10), %xmm10, %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10
    vaddsd  32(%rdi), %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r11)
    jmp     .Lvisc

.LcpFL:
    vmovupd O_FLA(%rsp), %xmm0
    vmovupd %xmm0, (%r11)
    vmovupd O_FLA+16(%rsp), %xmm0
    vmovupd %xmm0, 16(%r11)
    vmovsd  O_FLA+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r11)
    jmp     .Lvisc
.LcpFR:
    vmovupd O_FRA(%rsp), %xmm0
    vmovupd %xmm0, (%r11)
    vmovupd O_FRA+16(%rsp), %xmm0
    vmovupd %xmm0, 16(%r11)
    vmovsd  O_FRA+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r11)
    jmp     .Lvisc
.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, (%r11)
    vmovupd %xmm0, 16(%r11)
    vmovsd  %xmm0, 32(%r11)

    /* ---------------- artificial viscosity ---------------- */
.Lvisc:
    lea     3(%rbx), %rax
    lea     (%rax,%rax,6), %rax
    shl     $3, %rax
    add     %r12, %rax
    mov     %rax, %r9                       /* &q[cell f-1] */
    vmovsd  8(%r9), %xmm0
    vsubsd  64(%r9), %xmm0, %xmm0           /* uA - uB */
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  O_CVISC(%rsp), %xmm0, %xmm0     /* nu */
    vmovsd  (%r9), %xmm2                    /* rhoA */
    vmovsd  56(%r9), %xmm3                  /* rhoB */
    vmovsd  8(%r9), %xmm4
    vmovsd  64(%r9), %xmm5
    vmovsd  16(%r9), %xmm6
    vmovsd  72(%r9), %xmm7
    vmovsd  24(%r9), %xmm8
    vmovsd  80(%r9), %xmm9
    vsubsd  %xmm3, %xmm2, %xmm10            /* d0 */
    vmulsd  %xmm4, %xmm2, %xmm11
    vmulsd  %xmm5, %xmm3, %xmm1
    vsubsd  %xmm1, %xmm11, %xmm11           /* d1 */
    vmulsd  %xmm6, %xmm2, %xmm12
    vmulsd  %xmm7, %xmm3, %xmm1
    vsubsd  %xmm1, %xmm12, %xmm12           /* d2 */
    vmulsd  %xmm8, %xmm2, %xmm13
    vmulsd  %xmm9, %xmm3, %xmm1
    vsubsd  %xmm1, %xmm13, %xmm13           /* d3 */
    vmulsd  %xmm4, %xmm4, %xmm14
    vmulsd  %xmm6, %xmm6, %xmm1
    vaddsd  %xmm1, %xmm14, %xmm14
    vmulsd  %xmm8, %xmm8, %xmm1
    vaddsd  %xmm1, %xmm14, %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vmulsd  .LC_05(%rip), %xmm14, %xmm14
    vaddsd  48(%r9), %xmm14, %xmm14         /* EA */
    vmulsd  %xmm5, %xmm5, %xmm15
    vmulsd  %xmm7, %xmm7, %xmm1
    vaddsd  %xmm1, %xmm15, %xmm15
    vmulsd  %xmm9, %xmm9, %xmm1
    vaddsd  %xmm1, %xmm15, %xmm15
    vmulsd  %xmm3, %xmm15, %xmm15
    vmulsd  .LC_05(%rip), %xmm15, %xmm15
    vaddsd  104(%r9), %xmm15, %xmm15        /* EB */
    vsubsd  %xmm15, %xmm14, %xmm14          /* d4 */
    vmulsd  %xmm0, %xmm10, %xmm10
    vaddsd  (%r11), %xmm10, %xmm10
    vmovsd  %xmm10, (%r11)
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  8(%r11), %xmm11, %xmm11
    vmovsd  %xmm11, 8(%r11)
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  16(%r11), %xmm12, %xmm12
    vmovsd  %xmm12, 16(%r11)
    vmulsd  %xmm0, %xmm13, %xmm13
    vaddsd  24(%r11), %xmm13, %xmm13
    vmovsd  %xmm13, 24(%r11)
    vmulsd  %xmm0, %xmm14, %xmm14
    vaddsd  32(%r11), %xmm14, %xmm14
    vmovsd  %xmm14, 32(%r11)

/* ---------------- advance ---------------- */
.Lnext:
    vmovsd  O_F1(%rsp), %xmm0
    vmovsd  %xmm0, O_F0(%rsp)
    vmovsd  O_F2(%rsp), %xmm0
    vmovsd  %xmm0, O_F1(%rsp)
    vmovupd O_CR(%rsp), %xmm0
    vmovupd %xmm0, O_PR(%rsp)
    vmovupd O_CR+16(%rsp), %xmm0
    vmovupd %xmm0, O_PR+16(%rsp)
    vmovupd O_CR+32(%rsp), %xmm0
    vmovupd %xmm0, O_PR+32(%rsp)
    vmovsd  O_CR+48(%rsp), %xmm0
    vmovsd  %xmm0, O_PR+48(%rsp)
    inc     %rbx
    cmp     %r15, %rbx
    jle     .Lcell

    add     $FRAME, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LC_ABS:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.LC_ONE:    .double 1.0
.LC_05:     .double 0.5
.LC_025:    .double 0.25
.LC_3:      .double 3.0
.LC_4:      .double 4.0
.LC_5:      .double 5.0
.LC_6:      .double 6.0
.LC_7:      .double 7.0
.LC_11:     .double 11.0
.LC_1312:   .double 1.08333333333333333333333333333333
.LC_01:     .double 0.1
.LC_03:     .double 0.3
.LC_06:     .double 0.6
.LC_075:    .double 0.75
.LC_085:    .double 0.85
.LC_D1:     .quad 0x3FB9999999999998          /* (double)0.85 - (double)0.75 */
.LC_E36:    .double 1e-36
.LC_T99:    .double 1e-99
    .section .note.GNU-stack,"",@progbits
