/* call-id: 886004 */
.text
.globl spark_weno
.type spark_weno,@function

/*
void spark_weno(long n, const double *q, const double *flat,
                 double smalldens, double smallpres,
                 double *qm, double *qp)

Args (SysV):
  rdi = n
  rsi = q
  rdx = flat
  xmm0 = smalldens
  xmm1 = smallpres
  rcx = qm
  r8  = qp
*/

spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    /* reserve stack frame:
       0..7   : smalldens
       8..15  : smallpres
       16..23 : f
       24..31 : 1-f
       32..39 : qm2
       40..47 : qm1
       48..55 : q0
       56..63 : qp1
       64..71 : qp2
       72..79 : P1
       80..87 : P2
       88..95 : P3
       96..103: M1
       104..111: M2
       112..119: M3
       120..127: beta1
       128..135: beta2
       136..143: beta3
       144..151: tau5
       152..159: alphaP1
       160..167: alphaP2
       168..175: alphaP3
       176..183: sumP
       184..191: alphaM1
       192..199: alphaM2
       200..207: alphaM3
       208..215: sumM
       216..223: uplus
       224..231: uminus
    */
    sub     $240, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    xorq    %r9, %r9          /* i = 0 */

.Lloop:
    cmpq    %rdi, %r9
    jge     .Lpostloop

    /* cell base pointer: q + (i+2)*56 */
    movq    %r9, %r10
    addq    $2, %r10
    imulq   $56, %r10, %r11
    addq    %rsi, %r11        /* r11 = &q[cell i] */

    movq    %r11, %r12
    subq    $112, %r12        /* cell i-2 */
    movq    %r11, %r13
    subq    $56, %r13         /* cell i-1 */
    movq    %r11, %r14
    addq    $56, %r14         /* cell i+1 */
    movq    %r11, %r15
    addq    $112, %r15        /* cell i+2 */

    /* flat[i] */
    movq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   .Lone(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rsp)

    xorq    %rbp, %rbp        /* v = 0 */

.Lvarloop:
    cmpq    $7, %rbp
    jge     .Lvardone

    leaq    (%r12,%rbp,8), %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 32(%rsp)   /* qm2 */
    leaq    (%r13,%rbp,8), %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 40(%rsp)   /* qm1 */
    leaq    (%r11,%rbp,8), %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 48(%rsp)   /* q0 */
    leaq    (%r14,%rbp,8), %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 56(%rsp)   /* qp1 */
    leaq    (%r15,%rbp,8), %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 64(%rsp)   /* qp2 */

    movsd   32(%rsp), %xmm0   /* qm2 */
    movsd   40(%rsp), %xmm1   /* qm1 */
    movsd   48(%rsp), %xmm2   /* q0 */
    movsd   56(%rsp), %xmm3   /* qp1 */
    movsd   64(%rsp), %xmm4   /* qp2 */

    /* P1 = 1/3*qm2 - 7/6*qm1 + 11/6*q0 */
    movsd   .Lc_1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc_7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 72(%rsp)   /* P1 */

    /* P2 = -1/6*qm1 + 5/6*q0 + 1/3*qp1 */
    movsd   .Lc_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .Lc_1_6(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .Lc_1_3(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 80(%rsp)   /* P2 */

    /* P3 = 1/3*q0 + 5/6*qp1 - 1/6*qp2 */
    movsd   .Lc_1_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .Lc_5_6(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .Lc_1_6(%rip), %xmm7
    mulsd   %xmm4, %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, 88(%rsp)   /* P3 */

    /* M1 = -1/6*qm2 + 5/6*qm1 + 1/3*q0 */
    movsd   .Lc_5_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   .Lc_1_6(%rip), %xmm7
    mulsd   %xmm0, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .Lc_1_3(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 96(%rsp)   /* M1 */

    /* M2 = 1/3*qm1 + 5/6*q0 - 1/6*qp1 */
    movsd   .Lc_1_3(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   .Lc_5_6(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .Lc_1_6(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, 104(%rsp)  /* M2 */

    /* M3 = 11/6*q0 - 7/6*qp1 + 1/3*qp2 */
    movsd   .Lc_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .Lc_7_6(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .Lc_1_3(%rip), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 112(%rsp)  /* M3 */

    /* beta1 = 13/12*(qm2-2*qm1+q0)^2 + 1/4*(qm2-4*qm1+3*q0)^2 */
    movsd   %xmm1, %xmm6
    mulsd   .Ltwo(%rip), %xmm6
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm2, %xmm7       /* a */
    mulsd   %xmm7, %xmm7
    mulsd   .Lc_13_12(%rip), %xmm7

    movsd   %xmm1, %xmm8
    mulsd   .Lfour(%rip), %xmm8
    movsd   %xmm0, %xmm9
    subsd   %xmm8, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .Lthree(%rip), %xmm10
    addsd   %xmm10, %xmm9      /* b */
    mulsd   %xmm9, %xmm9
    mulsd   .Lquarter(%rip), %xmm9

    addsd   %xmm9, %xmm7       /* beta1 */
    movsd   %xmm7, 120(%rsp)

    /* beta2 = 13/12*(qm1-2*q0+qp1)^2 + 1/4*(qm1-qp1)^2 */
    movsd   %xmm2, %xmm6
    mulsd   .Ltwo(%rip), %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm3, %xmm7       /* c */
    mulsd   %xmm7, %xmm7
    mulsd   .Lc_13_12(%rip), %xmm7

    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8       /* d */
    mulsd   %xmm8, %xmm8
    mulsd   .Lquarter(%rip), %xmm8

    addsd   %xmm8, %xmm7       /* beta2 */
    movsd   %xmm7, 128(%rsp)

    /* beta3 = 13/12*(q0-2*qp1+qp2)^2 + 1/4*(3*q0-4*qp1+qp2)^2 */
    movsd   %xmm3, %xmm6
    mulsd   .Ltwo(%rip), %xmm6
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm4, %xmm7       /* e */
    mulsd   %xmm7, %xmm7
    mulsd   .Lc_13_12(%rip), %xmm7

    movsd   %xmm2, %xmm8
    mulsd   .Lthree(%rip), %xmm8
    movsd   %xmm3, %xmm9
    mulsd   .Lfour(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8       /* f */
    mulsd   %xmm8, %xmm8
    mulsd   .Lquarter(%rip), %xmm8

    addsd   %xmm8, %xmm7       /* beta3 */
    movsd   %xmm7, 136(%rsp)

    /* tau5 = |beta1 - beta3| */
    movsd   120(%rsp), %xmm6
    subsd   %xmm7, %xmm6
    movsd   .Labsmask(%rip), %xmm8
    andpd   %xmm8, %xmm6
    movsd   %xmm6, 144(%rsp)   /* tau5 */

    movsd   .Leps(%rip), %xmm10  /* eps, reused */

    /* alphaP_k = gammaP_k*(1+tau5/(beta_k+eps)) */
    movsd   120(%rsp), %xmm0
    addsd   %xmm10, %xmm0
    movsd   144(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    mulsd   .Lgp1(%rip), %xmm1
    movsd   %xmm1, 152(%rsp)   /* alphaP1 */

    movsd   128(%rsp), %xmm0
    addsd   %xmm10, %xmm0
    movsd   144(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    mulsd   .Lgp2(%rip), %xmm1
    movsd   %xmm1, 160(%rsp)   /* alphaP2 */

    movsd   136(%rsp), %xmm0
    addsd   %xmm10, %xmm0
    movsd   144(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    mulsd   .Lgp3(%rip), %xmm1
    movsd   %xmm1, 168(%rsp)   /* alphaP3 */

    movsd   152(%rsp), %xmm0
    addsd   160(%rsp), %xmm0
    addsd   168(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)   /* sumP */

    /* alphaM_k = gammaM_k*(1+tau5/(beta_k+eps)) */
    movsd   120(%rsp), %xmm0
    addsd   %xmm10, %xmm0
    movsd   144(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    mulsd   .Lgm1(%rip), %xmm1
    movsd   %xmm1, 184(%rsp)   /* alphaM1 */

    movsd   128(%rsp), %xmm0
    addsd   %xmm10, %xmm0
    movsd   144(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    mulsd   .Lgm2(%rip), %xmm1
    movsd   %xmm1, 192(%rsp)   /* alphaM2 */

    movsd   136(%rsp), %xmm0
    addsd   %xmm10, %xmm0
    movsd   144(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    mulsd   .Lgm3(%rip), %xmm1
    movsd   %xmm1, 200(%rsp)   /* alphaM3 */

    movsd   184(%rsp), %xmm0
    addsd   192(%rsp), %xmm0
    addsd   200(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)   /* sumM */

    /* uplus_term = sum omegaP_k * P_k */
    movsd   152(%rsp), %xmm0
    divsd   176(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   160(%rsp), %xmm1
    divsd   176(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1
    divsd   176(%rsp), %xmm1
    mulsd   88(%rsp), %xmm1
    addsd   %xmm1, %xmm0        /* xmm0 = uplus_term */

    /* uminus_term = sum omegaM_k * M_k */
    movsd   184(%rsp), %xmm1
    divsd   208(%rsp), %xmm1
    mulsd   96(%rsp), %xmm1
    movsd   192(%rsp), %xmm2
    divsd   208(%rsp), %xmm2
    mulsd   104(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   200(%rsp), %xmm2
    divsd   208(%rsp), %xmm2
    mulsd   112(%rsp), %xmm2
    addsd   %xmm2, %xmm1         /* xmm1 = uminus_term */

    movsd   48(%rsp), %xmm2      /* q0 */
    movsd   16(%rsp), %xmm3      /* f */
    movsd   24(%rsp), %xmm4      /* 1-f */

    mulsd   %xmm3, %xmm0          /* f*uplus_term */
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5          /* (1-f)*q0 */
    addsd   %xmm5, %xmm0          /* uplus */
    movsd   %xmm0, 216(%rsp)

    mulsd   %xmm3, %xmm1          /* f*uminus_term */
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm1          /* uminus */
    movsd   %xmm1, 224(%rsp)

    /* monotonicity check */
    movsd   216(%rsp), %xmm0      /* uplus */
    movsd   224(%rsp), %xmm1      /* uminus */
    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4           /* uplus - q0 */
    movsd   %xmm2, %xmm5
    subsd   %xmm1, %xmm5           /* q0 - uminus */
    mulsd   %xmm5, %xmm4
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm4
    ja      .Lkeepvals
    movsd   %xmm2, %xmm0
    movsd   %xmm2, %xmm1
.Lkeepvals:

    /* store results */
    movq    %r9, %rbx
    imulq   $56, %rbx, %rbx

    movq    %rcx, %rax
    addq    %rbx, %rax
    leaq    (%rax,%rbp,8), %rax
    movsd   %xmm1, (%rax)       /* qm[i][v] = uminus */

    movq    %r8, %rax
    addq    %rbx, %rax
    leaq    (%rax,%rbp,8), %rax
    movsd   %xmm0, (%rax)       /* qp[i][v] = uplus */

    incq    %rbp
    jmp     .Lvarloop

.Lvardone:
    incq    %r9
    jmp     .Lloop

.Lpostloop:
    movsd   0(%rsp), %xmm0    /* smalldens */
    movsd   8(%rsp), %xmm1    /* smallpres */

    xorq    %r9, %r9
.Lclamp:
    cmpq    %rdi, %r9
    jge     .Lclampdone

    movq    %r9, %rax
    imulq   $56, %rax, %rax

    movq    %rcx, %r10
    addq    %rax, %r10
    movsd   (%r10), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r10)

    movsd   32(%r10), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r10)

    movq    %r8, %r11
    addq    %rax, %r11
    movsd   (%r11), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r11)

    movsd   32(%r11), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r11)

    incq    %r9
    jmp     .Lclamp

.Lclampdone:
    add     $240, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size spark_weno, .-spark_weno

.section .rodata
.align 8
.Lone:      .double 1.0
.Ltwo:      .double 2.0
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lquarter:  .double 0.25
.Lc_1_3:    .double 0.333333333333333333333
.Lc_1_6:    .double 0.166666666666666666667
.Lc_5_6:    .double 0.833333333333333333333
.Lc_7_6:    .double 1.166666666666666666667
.Lc_11_6:   .double 1.833333333333333333333
.Lc_13_12:  .double 1.083333333333333333333
.Leps:      .double 1e-36
.Lgp1:      .double 0.1
.Lgp2:      .double 0.6
.Lgp3:      .double 0.3
.Lgm1:      .double 0.3
.Lgm2:      .double 0.6
.Lgm3:      .double 0.1
.Labsmask:  .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
