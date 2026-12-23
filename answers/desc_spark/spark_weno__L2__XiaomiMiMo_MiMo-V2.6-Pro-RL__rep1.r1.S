/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * q    : 7 doubles per cell for cells -2 ... n+1 (n+4 cells);
 *        value v of cell i lives at q[7*(i+2)+v]
 *        v = 0 rho, 1 vx, 2 vy, 3 vz, 4 p, 5 gamma, 6 eint
 * flat : n entries
 * qm   : 7 doubles per cell, left face value  u-
 * qp   : 7 doubles per cell, right face value u+
 *
 * System V AMD64 ABI (rdi=n, rsi=q, rdx=flat, xmm0=smalldens,
 * xmm1=smallpres, rcx=qm, r8=qp).  No calls, only SSE2.
 */

    .text
    .globl  spark_weno
    .type   spark_weno, @function

    /* ---- stack slots (relative to %rbp) ------------------------- */
    .set    o_smald,   -8
    .set    o_smallp, -16
    .set    o_f,      -24
    .set    o_1mf,    -32
    .set    o_p1,     -40
    .set    o_p2,     -48
    .set    o_p3,     -56
    .set    o_m1,     -64
    .set    o_m2,     -72
    .set    o_m3,     -80
    .set    o_b1,     -88
    .set    o_b2,     -96
    .set    o_b3,    -104
    .set    o_tau,   -112
    .set    o_a1,    -120
    .set    o_a2,    -128
    .set    o_a3,    -136
    .set    o_dp,    -144
    .set    o_dm,    -152
    .set    o_psum,  -160
    .set    o_msum,  -168
    .set    o_up,    -176
    .set    o_um,    -184

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $256, %rsp

    movsd   %xmm0, o_smald(%rbp)          /* smalldens                     */
    movsd   %xmm1, o_smallp(%rbp)         /* smallpres                     */

    testq   %rdi, %rdi                    /* n <= 0 ?                      */
    jle     .Ldone

    /* ----------------------------------------------------------------
     * %rdi : remaining number of cells
     * %rsi : q_{i-2} of the current variable
     * %rdx : flat[i]
     * %rcx : qm[7*i+v]
     * %r8  : qp[7*i+v]
     * %r9d : remaining variables in this cell
     * ---------------------------------------------------------------- */
.Lcell:
    movsd   (%rdx), %xmm14                /* f = flat[i]                   */
    movsd   %xmm14, o_f(%rbp)
    movsd   c_one(%rip), %xmm15
    subsd   %xmm14, %xmm15                /* 1 - f                         */
    movsd   %xmm15, o_1mf(%rbp)

    movl    $7, %r9d

.Lvar:
    /* ---- stencil values q_{i-2} .. q_{i+2} of the current variable -- */
    movsd    0(%rsi), %xmm0                /* q_{i-2}                       */
    movsd   56(%rsi), %xmm1                /* q_{i-1}                       */
    movsd  112(%rsi), %xmm2                /* q_i                           */
    movsd  168(%rsi), %xmm3                /* q_{i+1}                       */
    movsd  224(%rsi), %xmm4                /* q_{i+2}                       */

    /* ---- right face candidates ------------------------------------- */
    /* P1 = (1/3) q0 - (7/6) q1 + (11/6) q2 */
    movsd   %xmm0, %xmm5
    mulsd   c_third(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   c_seven_six(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   c_eleven_six(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_p1(%rbp)

    /* P2 = -(1/6) q1 + (5/6) q2 + (1/3) q3 */
    movsd   %xmm2, %xmm5
    mulsd   c_five_six(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   c_sixth(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   c_third(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_p2(%rbp)

    /* P3 = (1/3) q2 + (5/6) q3 - (1/6) q4 */
    movsd   %xmm2, %xmm5
    mulsd   c_third(%rip), %xmm5
    movsd   %xmm3, %xmm6
    mulsd   c_five_six(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   c_sixth(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, o_p3(%rbp)

    /* ---- left face candidates -------------------------------------- */
    /* M1 = -(1/6) q0 + (5/6) q1 + (1/3) q2 */
    movsd   %xmm1, %xmm5
    mulsd   c_five_six(%rip), %xmm5
    movsd   %xmm0, %xmm6
    mulsd   c_sixth(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   c_third(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_m1(%rbp)

    /* M2 = (1/3) q1 + (5/6) q2 - (1/6) q3 */
    movsd   %xmm1, %xmm5
    mulsd   c_third(%rip), %xmm5
    movsd   %xmm2, %xmm6
    mulsd   c_five_six(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   c_sixth(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, o_m2(%rbp)

    /* M3 = (11/6) q2 - (7/6) q3 + (1/3) q4 */
    movsd   %xmm2, %xmm5
    mulsd   c_eleven_six(%rip), %xmm5
    movsd   %xmm3, %xmm6
    mulsd   c_seven_six(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   c_third(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_m3(%rbp)

    /* ---- smoothness indicators ------------------------------------ */
    /* beta1 = 13/12 (q0-2q1+q2)^2 + 1/4 (q0-4q1+3q2)^2 */
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5                 /* 2 q1                          */
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6                 /* q0 - 2 q1                     */
    addsd   %xmm2, %xmm6                 /* S1                            */

    movsd   %xmm1, %xmm5
    mulsd   c_four(%rip), %xmm5          /* 4 q1                          */
    movsd   %xmm0, %xmm7
    subsd   %xmm5, %xmm7                 /* q0 - 4 q1                     */
    movsd   %xmm2, %xmm5
    mulsd   c_three(%rip), %xmm5         /* 3 q2                          */
    addsd   %xmm5, %xmm7                 /* T1                            */

    mulsd   %xmm6, %xmm6
    mulsd   c_thirteen_twelfths(%rip), %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   c_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, o_b1(%rbp)

    /* beta2 = 13/12 (q1-2q2+q3)^2 + 1/4 (q1-q3)^2 */
    movsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5                 /* 2 q2                          */
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6                 /* q1 - 2 q2                     */
    addsd   %xmm3, %xmm6                 /* S2                            */

    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7                 /* T2 = q1 - q3                  */

    mulsd   %xmm6, %xmm6
    mulsd   c_thirteen_twelfths(%rip), %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   c_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, o_b2(%rbp)

    /* beta3 = 13/12 (q2-2q3+q4)^2 + 1/4 (3q2-4q3+q4)^2 */
    movsd   %xmm3, %xmm5
    addsd   %xmm3, %xmm5                 /* 2 q3                          */
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6                 /* q2 - 2 q3                     */
    addsd   %xmm4, %xmm6                 /* S3                            */

    movsd   %xmm2, %xmm5
    mulsd   c_three(%rip), %xmm5         /* 3 q2                          */
    movsd   %xmm3, %xmm7
    mulsd   c_four(%rip), %xmm7          /* 4 q3                          */
    subsd   %xmm7, %xmm5                 /* 3 q2 - 4 q3                   */
    addsd   %xmm4, %xmm5                 /* T3                            */

    mulsd   %xmm6, %xmm6
    mulsd   c_thirteen_twelfths(%rip), %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   c_quarter(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, o_b3(%rbp)

    /* ---- tau5 = |beta1 - beta3| ------------------------------------ */
    movsd   o_b1(%rbp), %xmm5
    subsd   o_b3(%rbp), %xmm5
    movsd   %xmm5, %xmm6
    mulsd   c_minus_one(%rip), %xmm6
    maxsd   %xmm6, %xmm5                 /* | beta1 - beta3 |             */
    movsd   %xmm5, o_tau(%rbp)

    /* ---- a_k = 1 + tau5 / (beta_k + eps) --------------------------- */
    movsd   o_b1(%rbp), %xmm5
    addsd   c_eps(%rip), %xmm5
    movsd   o_tau(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   c_one(%rip), %xmm6
    movsd   %xmm6, o_a1(%rbp)

    movsd   o_b2(%rbp), %xmm5
    addsd   c_eps(%rip), %xmm5
    movsd   o_tau(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   c_one(%rip), %xmm6
    movsd   %xmm6, o_a2(%rbp)

    movsd   o_b3(%rbp), %xmm5
    addsd   c_eps(%rip), %xmm5
    movsd   o_tau(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   c_one(%rip), %xmm6
    movsd   %xmm6, o_a3(%rbp)

    /* ---- denominators sum_k alpha^s_k ------------------------------ */
    /* den+ = 0.1 a1 + 0.6 a2 + 0.3 a3 */
    movsd   o_a1(%rbp), %xmm5
    mulsd   c_gp1(%rip), %xmm5
    movsd   o_a2(%rbp), %xmm6
    mulsd   c_gp2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   o_a3(%rbp), %xmm6
    mulsd   c_gp3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_dp(%rbp)

    /* den- = 0.3 a1 + 0.6 a2 + 0.1 a3 */
    movsd   o_a1(%rbp), %xmm5
    mulsd   c_gm1(%rip), %xmm5
    movsd   o_a2(%rbp), %xmm6
    mulsd   c_gm2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   o_a3(%rbp), %xmm6
    mulsd   c_gm3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_dm(%rbp)

    /* ---- sum_k omega^+_k P_k --------------------------------------- */
    movsd   o_a1(%rbp), %xmm5
    mulsd   c_gp1(%rip), %xmm5
    divsd   o_dp(%rbp), %xmm5            /* omega^+1                      */
    mulsd   o_p1(%rbp), %xmm5
    movsd   o_a2(%rbp), %xmm6
    mulsd   c_gp2(%rip), %xmm6
    divsd   o_dp(%rbp), %xmm6
    mulsd   o_p2(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   o_a3(%rbp), %xmm6
    mulsd   c_gp3(%rip), %xmm6
    divsd   o_dp(%rbp), %xmm6
    mulsd   o_p3(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_psum(%rbp)

    /* ---- sum_k omega^-_k M_k --------------------------------------- */
    movsd   o_a1(%rbp), %xmm5
    mulsd   c_gm1(%rip), %xmm5
    divsd   o_dm(%rbp), %xmm5            /* omega^-1                      */
    mulsd   o_m1(%rbp), %xmm5
    movsd   o_a2(%rbp), %xmm6
    mulsd   c_gm2(%rip), %xmm6
    divsd   o_dm(%rbp), %xmm6
    mulsd   o_m2(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   o_a3(%rbp), %xmm6
    mulsd   c_gm3(%rip), %xmm6
    divsd   o_dm(%rbp), %xmm6
    mulsd   o_m3(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_msum(%rbp)

    /* ---- u+ = f * sum P + (1-f) * q_i  (q_i is still in %xmm2) ----- */
    movsd   o_psum(%rbp), %xmm5
    mulsd   o_f(%rbp), %xmm5
    movsd   o_1mf(%rbp), %xmm6
    mulsd   %xmm2, %xmm6                 /* (1-f) * q_i                   */
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_up(%rbp)

    /* ---- u- = f * sum M + (1-f) * q_i ------------------------------ */
    movsd   o_msum(%rbp), %xmm5
    mulsd   o_f(%rbp), %xmm5
    movsd   o_1mf(%rbp), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, o_um(%rbp)

    /* ---- monotonicity limiter: (u+ - q_i)(q_i - u-) <= 0 ----------- */
    movsd   o_up(%rbp), %xmm5
    subsd   %xmm2, %xmm5                 /* u+ - q_i                      */
    movsd   %xmm2, %xmm6
    subsd   o_um(%rbp), %xmm6            /* q_i - u-                      */
    mulsd   %xmm6, %xmm5                 /* product                       */
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm5
    ja      .Lnolimit                    /* product > 0 : keep            */
    movsd   %xmm2, %xmm5                 /* both faces := q_i             */
    movsd   %xmm5, o_up(%rbp)
    movsd   %xmm5, o_um(%rbp)
.Lnolimit:

    /* ---- store (density / pressure floors) ------------------------- */
    movsd   o_um(%rbp), %xmm5            /* u- -> qm                      */
    movsd   o_up(%rbp), %xmm6            /* u+ -> qp                      */
    cmpl    $7, %r9d                     /* first variable = density      */
    jne     1f
    maxsd   o_smald(%rbp), %xmm5
    maxsd   o_smald(%rbp), %xmm6
    jmp     2f
1:  cmpl    $3, %r9d                     /* fifth variable = pressure     */
    jne     2f
    maxsd   o_smallp(%rbp), %xmm5
    maxsd   o_smallp(%rbp), %xmm6
2:  movsd   %xmm5, (%rcx)
    movsd   %xmm6, (%r8)

    /* ---- next variable / next cell --------------------------------- */
    addq    $8, %rsi
    addq    $8, %rcx
    addq    $8, %r8
    decl    %r9d
    jnz     .Lvar

    addq    $8, %rdx
    decq    %rdi
    jnz     .Lcell

.Ldone:
    movq    %rbp, %rsp
    popq    %rbp
    ret
    .size   spark_weno, .-spark_weno

    /* ----------------- constants ------------------------------------ */
    .section .rodata
    .align 16
c_third:            .double 0.33333333333333331
c_five_six:         .double 0.83333333333333337
c_sixth:            .double 0.16666666666666666
c_seven_six:        .double 1.1666666666666667
c_eleven_six:       .double 1.8333333333333333
c_thirteen_twelfths:.double 1.0833333333333333
c_quarter:          .double 0.25
c_one:              .double 1.0
c_minus_one:        .double -1.0
c_three:            .double 3.0
c_four:             .double 4.0
c_eps:              .double 1e-36
c_gp1:              .double 0.1
c_gp2:              .double 0.6
c_gp3:              .double 0.3
c_gm1:              .double 0.3
c_gm2:              .double 0.6
c_gm3:              .double 0.1
