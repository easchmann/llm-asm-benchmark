/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV AMD64 args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *                  rcx=qm, r8=qp
 *
 * Pure scalar SSE2 double-precision implementation, one variable at a time,
 * one cell at a time. No calls to other functions.
 */

    .text
    .globl spark_weno
    .type spark_weno,@function

/* Stack frame (after prologue, relative to %rsp), fixed size FRAME bytes:
 *   0   : smalldens
 *   8   : smallpres
 *   16  : f        (flat[i])
 *   24  : one_minus_f
 *   32  : qm_out ptr for current cell
 *   40  : qp_out ptr for current cell
 *   48  : beta1
 *   56  : beta2
 *   64  : beta3
 *   72  : tau5
 *   80  : omegaP1
 *   88  : omegaP2
 *   96  : omegaP3
 *   104 : omegaM1
 *   112 : omegaM2
 *   120 : omegaM3
 *   128 : q0 (current variable's center value)
 */
    .equ F_SMALLDENS, 0
    .equ F_SMALLPRES, 8
    .equ F_F,         16
    .equ F_OMF,       24
    .equ F_QMOUT,     32
    .equ F_QPOUT,     40
    .equ F_BETA1,     48
    .equ F_BETA2,     56
    .equ F_BETA3,     64
    .equ F_TAU5,      72
    .equ F_OMP1,       80
    .equ F_OMP2,       88
    .equ F_OMP3,       96
    .equ F_OMM1,       104
    .equ F_OMM2,       112
    .equ F_OMM3,       120
    .equ F_Q0,         128
    .equ FRAME,        144

spark_weno:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $FRAME, %rsp

    movsd   %xmm0, F_SMALLDENS(%rsp)
    movsd   %xmm1, F_SMALLPRES(%rsp)

    movq    %rdi, %rbp          /* n */
    movq    %rsi, %r12          /* q */
    movq    %rdx, %r13          /* flat */
    movq    %rcx, %r14          /* qm */
    movq    %r8,  %r15          /* qp */

    xorq    %rbx, %rbx          /* i */

.Lcell_loop:
    /* pointer to q[i] cell (k=0): offset = (i+2)*56 bytes */
    movq    %rbx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    %r12, %rax
    movq    %rax, %r8           /* q0 base */
    leaq    -112(%r8), %r9      /* qm2 base */
    leaq    -56(%r8), %r10      /* qm1 base */
    leaq    56(%r8), %r11       /* qp1 base */
    leaq    112(%r8), %rdx      /* qp2 base */

    movq    %rbx, %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%r14,%rcx), %rax
    movq    %rax, F_QMOUT(%rsp)
    leaq    (%r15,%rcx), %rax
    movq    %rax, F_QPOUT(%rsp)

    movsd   (%r13,%rbx,8), %xmm0
    movsd   %xmm0, F_F(%rsp)
    movsd   .Lone(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, F_OMF(%rsp)

    xorq    %rcx, %rcx          /* v = 0..6 */

.Lvar_loop:
    movsd   (%r9,%rcx,8), %xmm0   /* qm2 */
    movsd   (%r10,%rcx,8), %xmm1  /* qm1 */
    movsd   (%r8,%rcx,8), %xmm2   /* q0  */
    movsd   (%r11,%rcx,8), %xmm3  /* qp1 */
    movsd   (%rdx,%rcx,8), %xmm4  /* qp2 */
    movsd   %xmm2, F_Q0(%rsp)

    /* ---- P1,P2,P3 ---- kept in xmm8,xmm9,xmm10 */
    movsd   .Lc_1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc_7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm8            /* P1 */

    movsd   .Lc_1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   .Lc_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    movsd   .Lc_1_3(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm9            /* P2 */

    movsd   .Lc_1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc_5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc_1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm10           /* P3 */

    /* ---- M1,M2,M3 ---- kept in xmm11,xmm12,xmm13 */
    movsd   .Lc_1_6(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc_5_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    movsd   .Lc_1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm11           /* M1 */

    movsd   .Lc_1_3(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   .Lc_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc_1_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm12           /* M2 */

    movsd   .Lc_11_6(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc_7_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc_1_3(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm13           /* M3 */

    /* ---- beta1 ---- */
    movsd   %xmm0, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5             /* a1 = qm2-2qm1+q0 */
    mulsd   %xmm5, %xmm5

    movsd   %xmm0, %xmm6
    movsd   .Lfour(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .Lthree(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6             /* b1 = qm2-4qm1+3q0 */
    mulsd   %xmm6, %xmm6

    movsd   .Lc_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    movsd   .Lquarter(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, F_BETA1(%rsp)

    /* ---- beta2 ---- */
    movsd   %xmm1, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5             /* a2 = qm1-2q0+qp1 */
    mulsd   %xmm5, %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6             /* b2 = qm1-qp1 */
    mulsd   %xmm6, %xmm6

    movsd   .Lc_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    movsd   .Lquarter(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, F_BETA2(%rsp)

    /* ---- beta3 ---- */
    movsd   %xmm2, %xmm5
    movsd   .Ltwo(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5             /* a3 = q0-2qp1+qp2 */
    mulsd   %xmm5, %xmm5

    movsd   .Lthree(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .Lfour(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6             /* b3 = 3q0-4qp1+qp2 */
    mulsd   %xmm6, %xmm6

    movsd   .Lc_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    movsd   .Lquarter(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, F_BETA3(%rsp)

    /* tau5 = |beta1 - beta3| */
    movsd   F_BETA1(%rsp), %xmm5
    subsd   %xmm7, %xmm5
    movsd   .Labsmask(%rip), %xmm6
    andpd   %xmm6, %xmm5
    movsd   %xmm5, F_TAU5(%rsp)

    /* ---- omegaP1,2,3 ---- */
    movsd   .Leps(%rip), %xmm6
    movsd   F_TAU5(%rsp), %xmm15     /* keep tau5 handy */

    movsd   F_BETA1(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movapd  %xmm15, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   .LgP1(%rip), %xmm0
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2             /* alphaP1 */

    movsd   F_BETA2(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movapd  %xmm15, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   .LgP2(%rip), %xmm0
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm3             /* alphaP2 */

    movsd   F_BETA3(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movapd  %xmm15, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   .LgP3(%rip), %xmm0
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm4              /* alphaP3 */

    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movapd  %xmm2, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, F_OMP1(%rsp)
    movapd  %xmm3, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, F_OMP2(%rsp)
    movapd  %xmm4, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, F_OMP3(%rsp)

    /* ---- omegaM1,2,3 ---- */
    movsd   F_BETA1(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movapd  %xmm15, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   .LgM1(%rip), %xmm0
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2              /* alphaM1 */

    movsd   F_BETA2(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movapd  %xmm15, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   .LgM2(%rip), %xmm0
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm3               /* alphaM2 */

    movsd   F_BETA3(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movapd  %xmm15, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   .LgM3(%rip), %xmm0
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm4                /* alphaM3 */

    movapd  %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movapd  %xmm2, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, F_OMM1(%rsp)
    movapd  %xmm3, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, F_OMM2(%rsp)
    movapd  %xmm4, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, F_OMM3(%rsp)

    /* ---- uplus = f*(sum omegaP*P) + (1-f)*q0 ---- */
    movsd   F_OMP1(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   F_OMP2(%rsp), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   F_OMP3(%rsp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0              /* sum */
    movsd   F_F(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   F_OMF(%rsp), %xmm1
    movsd   F_Q0(%rsp), %xmm7
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0              /* uplus in xmm0 */

    /* ---- uminus = f*(sum omegaM*M) + (1-f)*q0 ---- */
    movsd   F_OMM1(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    movsd   F_OMM2(%rsp), %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm1
    movsd   F_OMM3(%rsp), %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm2, %xmm1               /* sum */
    movsd   F_F(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   F_OMF(%rsp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1               /* uminus in xmm1 */

    /* monotonic check: (uplus-q0)*(q0-uminus) <= 0 => uplus=uminus=q0 */
    movsd   %xmm0, %xmm2
    subsd   %xmm7, %xmm2               /* uplus - q0 */
    movsd   %xmm7, %xmm3
    subsd   %xmm1, %xmm3               /* q0 - uminus */
    mulsd   %xmm3, %xmm2                /* product */
    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm2
    ja      .Lkeep                      /* product > 0 -> keep values */
    movsd   %xmm7, %xmm0
    movsd   %xmm7, %xmm1
.Lkeep:

    /* clamp density (v==0) and pressure (v==4) */
    cmpq    $0, %rcx
    jne     .Lnotdens
    movsd   F_SMALLDENS(%rsp), %xmm5
    maxsd   %xmm5, %xmm0
    maxsd   %xmm5, %xmm1
    jmp     .Lstore
.Lnotdens:
    cmpq    $4, %rcx
    jne     .Lstore
    movsd   F_SMALLPRES(%rsp), %xmm5
    maxsd   %xmm5, %xmm0
    maxsd   %xmm5, %xmm1

.Lstore:
    movq    F_QPOUT(%rsp), %rax
    movsd   %xmm0, (%rax,%rcx,8)
    movq    F_QMOUT(%rsp), %rax
    movsd   %xmm1, (%rax,%rcx,8)

    incq    %rcx
    cmpq    $7, %rcx
    jl      .Lvar_loop

    incq    %rbx
    cmpq    %rbp, %rbx
    jl      .Lcell_loop

    addq    $FRAME, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Lret:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 8
.Lone:       .double 1.0
.Ltwo:       .double 2.0
.Lthree:     .double 3.0
.Lfour:      .double 4.0
.Lquarter:   .double 0.25
.Leps:       .double 1e-36
.Lc_1_3:     .double 0.33333333333333333333
.Lc_1_6:     .double 0.16666666666666666667
.Lc_5_6:     .double 0.83333333333333333333
.Lc_7_6:     .double 1.16666666666666666667
.Lc_11_6:    .double 1.83333333333333333333
.Lc_13_12:   .double 1.08333333333333333333
.LgP1:       .double 0.1
.LgP2:       .double 0.6
.LgP3:       .double 0.3
.LgM1:       .double 0.3
.LgM2:       .double 0.6
.LgM3:       .double 0.1
    .align 16
.Labsmask:   .quad 0x7fffffffffffffff
             .quad 0x7fffffffffffffff
