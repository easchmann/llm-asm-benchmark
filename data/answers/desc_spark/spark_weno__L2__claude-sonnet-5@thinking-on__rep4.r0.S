/* spark_weno: WENO-Z reconstruction
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV x86-64 argument mapping:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

    .section .rodata
    .align 8
c1_3:       .double 0.33333333333333331
c5_6:       .double 0.83333333333333337
c7_6:       .double 1.1666666666666667
c11_6:      .double 1.8333333333333333
c1_6:       .double 0.16666666666666666
neg_c1_6:   .double -0.16666666666666666
neg_c7_6:   .double -1.1666666666666667
c13_12:     .double 1.0833333333333333
c1_4:       .double 0.25
neg2_c:     .double -2.0
neg4_c:     .double -4.0
c3_c:       .double 3.0
eps_c:      .double 1e-36
one_c:      .double 1.0
gp1_c:      .double 0.1
gp2_c:      .double 0.6
gp3_c:      .double 0.3
gm1_c:      .double 0.3
gm2_c:      .double 0.6
gm3_c:      .double 0.1

    .align 16
absmask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .section .text
    .globl spark_weno
    .type spark_weno,@function

/* stack frame offsets */
.equ OFF_SMALLDENS, 0
.equ OFF_SMALLPRES, 8
.equ OFF_F,        16
.equ OFF_ONEMF,     24
.equ OFF_QM2,       32
.equ OFF_QM1,       40
.equ OFF_Q0,        48
.equ OFF_QP1,       56
.equ OFF_QP2,       64
.equ OFF_BETA1,     72
.equ OFF_BETA2,     80
.equ OFF_BETA3,     88
.equ OFF_TAU5,      96
.equ OFF_R1,        104
.equ OFF_R2,        112
.equ OFF_R3,        120
.equ OFF_OMP1,      128
.equ OFF_OMP2,      136
.equ OFF_OMP3,      144
.equ OFF_OMM1,      152
.equ OFF_OMM2,      160
.equ OFF_OMM3,      168
.equ OFF_PSUM,      176
.equ OFF_MSUM,      184
.equ OFF_UPLUS,     192
.equ OFF_UMINUS,    200
.equ OFF_TMPB,      208
.equ FRAME_SIZE,    224

    .macro DOVAR OFF, CLAMP
    movsd \OFF(%r10), %xmm0
    movsd %xmm0, OFF_QM2(%rsp)
    movsd (56+\OFF)(%r10), %xmm0
    movsd %xmm0, OFF_QM1(%rsp)
    movsd (112+\OFF)(%r10), %xmm0
    movsd %xmm0, OFF_Q0(%rsp)
    movsd (168+\OFF)(%r10), %xmm0
    movsd %xmm0, OFF_QP1(%rsp)
    movsd (224+\OFF)(%r10), %xmm0
    movsd %xmm0, OFF_QP2(%rsp)

    /* beta1 */
    movsd OFF_QM2(%rsp), %xmm0
    movsd OFF_QM1(%rsp), %xmm1
    mulsd neg2_c(%rip), %xmm1
    addsd %xmm1, %xmm0
    addsd OFF_Q0(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd c13_12(%rip), %xmm0
    movsd %xmm0, OFF_TMPB(%rsp)

    movsd OFF_QM2(%rsp), %xmm0
    movsd OFF_QM1(%rsp), %xmm1
    mulsd neg4_c(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    mulsd c3_c(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    mulsd c1_4(%rip), %xmm0
    addsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_BETA1(%rsp)

    /* beta2 */
    movsd OFF_QM1(%rsp), %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    mulsd neg2_c(%rip), %xmm1
    addsd %xmm1, %xmm0
    addsd OFF_QP1(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd c13_12(%rip), %xmm0
    movsd %xmm0, OFF_TMPB(%rsp)

    movsd OFF_QM1(%rsp), %xmm0
    subsd OFF_QP1(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd c1_4(%rip), %xmm0
    addsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_BETA2(%rsp)

    /* beta3 */
    movsd OFF_Q0(%rsp), %xmm0
    movsd OFF_QP1(%rsp), %xmm1
    mulsd neg2_c(%rip), %xmm1
    addsd %xmm1, %xmm0
    addsd OFF_QP2(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd c13_12(%rip), %xmm0
    movsd %xmm0, OFF_TMPB(%rsp)

    movsd OFF_Q0(%rsp), %xmm0
    mulsd c3_c(%rip), %xmm0
    movsd OFF_QP1(%rsp), %xmm1
    mulsd neg4_c(%rip), %xmm1
    addsd %xmm1, %xmm0
    addsd OFF_QP2(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd c1_4(%rip), %xmm0
    addsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_BETA3(%rsp)

    /* tau5 = |beta1 - beta3| */
    movsd OFF_BETA1(%rsp), %xmm0
    subsd OFF_BETA3(%rsp), %xmm0
    andpd absmask(%rip), %xmm0
    movsd %xmm0, OFF_TAU5(%rsp)

    /* r1,r2,r3 = 1 + tau5/(beta_k+eps) */
    movsd OFF_BETA1(%rsp), %xmm1
    addsd eps_c(%rip), %xmm1
    movsd OFF_TAU5(%rsp), %xmm0
    divsd %xmm1, %xmm0
    addsd one_c(%rip), %xmm0
    movsd %xmm0, OFF_R1(%rsp)

    movsd OFF_BETA2(%rsp), %xmm1
    addsd eps_c(%rip), %xmm1
    movsd OFF_TAU5(%rsp), %xmm0
    divsd %xmm1, %xmm0
    addsd one_c(%rip), %xmm0
    movsd %xmm0, OFF_R2(%rsp)

    movsd OFF_BETA3(%rsp), %xmm1
    addsd eps_c(%rip), %xmm1
    movsd OFF_TAU5(%rsp), %xmm0
    divsd %xmm1, %xmm0
    addsd one_c(%rip), %xmm0
    movsd %xmm0, OFF_R3(%rsp)

    /* alphaP_k = gp_k * r_k, stored temporarily in OMP slots */
    movsd OFF_R1(%rsp), %xmm0
    mulsd gp1_c(%rip), %xmm0
    movsd %xmm0, OFF_OMP1(%rsp)
    movsd OFF_R2(%rsp), %xmm0
    mulsd gp2_c(%rip), %xmm0
    movsd %xmm0, OFF_OMP2(%rsp)
    movsd OFF_R3(%rsp), %xmm0
    mulsd gp3_c(%rip), %xmm0
    movsd %xmm0, OFF_OMP3(%rsp)

    movsd OFF_OMP1(%rsp), %xmm0
    addsd OFF_OMP2(%rsp), %xmm0
    addsd OFF_OMP3(%rsp), %xmm0
    movsd %xmm0, OFF_TMPB(%rsp)

    movsd OFF_OMP1(%rsp), %xmm0
    divsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_OMP1(%rsp)
    movsd OFF_OMP2(%rsp), %xmm0
    divsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_OMP2(%rsp)
    movsd OFF_OMP3(%rsp), %xmm0
    divsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_OMP3(%rsp)

    /* alphaM_k = gm_k * r_k, stored temporarily in OMM slots */
    movsd OFF_R1(%rsp), %xmm0
    mulsd gm1_c(%rip), %xmm0
    movsd %xmm0, OFF_OMM1(%rsp)
    movsd OFF_R2(%rsp), %xmm0
    mulsd gm2_c(%rip), %xmm0
    movsd %xmm0, OFF_OMM2(%rsp)
    movsd OFF_R3(%rsp), %xmm0
    mulsd gm3_c(%rip), %xmm0
    movsd %xmm0, OFF_OMM3(%rsp)

    movsd OFF_OMM1(%rsp), %xmm0
    addsd OFF_OMM2(%rsp), %xmm0
    addsd OFF_OMM3(%rsp), %xmm0
    movsd %xmm0, OFF_TMPB(%rsp)

    movsd OFF_OMM1(%rsp), %xmm0
    divsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_OMM1(%rsp)
    movsd OFF_OMM2(%rsp), %xmm0
    divsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_OMM2(%rsp)
    movsd OFF_OMM3(%rsp), %xmm0
    divsd OFF_TMPB(%rsp), %xmm0
    movsd %xmm0, OFF_OMM3(%rsp)

    /* P1, Psum init */
    movsd OFF_QM2(%rsp), %xmm0
    mulsd c1_3(%rip), %xmm0
    movsd OFF_QM1(%rsp), %xmm1
    mulsd neg_c7_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    mulsd c11_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd OFF_OMP1(%rsp), %xmm0
    movsd %xmm0, OFF_PSUM(%rsp)

    /* P2 */
    movsd OFF_QM1(%rsp), %xmm0
    mulsd neg_c1_6(%rip), %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    mulsd c5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_QP1(%rsp), %xmm1
    mulsd c1_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd OFF_OMP2(%rsp), %xmm0
    addsd OFF_PSUM(%rsp), %xmm0
    movsd %xmm0, OFF_PSUM(%rsp)

    /* P3 */
    movsd OFF_Q0(%rsp), %xmm0
    mulsd c1_3(%rip), %xmm0
    movsd OFF_QP1(%rsp), %xmm1
    mulsd c5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_QP2(%rsp), %xmm1
    mulsd neg_c1_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd OFF_OMP3(%rsp), %xmm0
    addsd OFF_PSUM(%rsp), %xmm0
    movsd %xmm0, OFF_PSUM(%rsp)

    /* M1, Msum init */
    movsd OFF_QM2(%rsp), %xmm0
    mulsd neg_c1_6(%rip), %xmm0
    movsd OFF_QM1(%rsp), %xmm1
    mulsd c5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    mulsd c1_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd OFF_OMM1(%rsp), %xmm0
    movsd %xmm0, OFF_MSUM(%rsp)

    /* M2 */
    movsd OFF_QM1(%rsp), %xmm0
    mulsd c1_3(%rip), %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    mulsd c5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_QP1(%rsp), %xmm1
    mulsd neg_c1_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd OFF_OMM2(%rsp), %xmm0
    addsd OFF_MSUM(%rsp), %xmm0
    movsd %xmm0, OFF_MSUM(%rsp)

    /* M3 */
    movsd OFF_Q0(%rsp), %xmm0
    mulsd c11_6(%rip), %xmm0
    movsd OFF_QP1(%rsp), %xmm1
    mulsd neg_c7_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_QP2(%rsp), %xmm1
    mulsd c1_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd OFF_OMM3(%rsp), %xmm0
    addsd OFF_MSUM(%rsp), %xmm0
    movsd %xmm0, OFF_MSUM(%rsp)

    /* uplus = f*Psum + (1-f)*q0 */
    movsd OFF_PSUM(%rsp), %xmm0
    mulsd OFF_F(%rsp), %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    mulsd OFF_ONEMF(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_UPLUS(%rsp)

    /* uminus = f*Msum + (1-f)*q0 */
    movsd OFF_MSUM(%rsp), %xmm0
    mulsd OFF_F(%rsp), %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    mulsd OFF_ONEMF(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_UMINUS(%rsp)

    /* merge: if (uplus-q0)*(q0-uminus) <= 0 then uplus=uminus=q0 */
    movsd OFF_UPLUS(%rsp), %xmm0
    subsd OFF_Q0(%rsp), %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    subsd OFF_UMINUS(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    cmplesd %xmm1, %xmm0
    movapd %xmm0, %xmm1

    movsd OFF_Q0(%rsp), %xmm2
    andpd %xmm0, %xmm2
    movsd OFF_UPLUS(%rsp), %xmm3
    andnpd %xmm3, %xmm0
    orpd %xmm2, %xmm0
    movsd %xmm0, OFF_UPLUS(%rsp)

    movsd OFF_Q0(%rsp), %xmm2
    andpd %xmm1, %xmm2
    movsd OFF_UMINUS(%rsp), %xmm3
    andnpd %xmm3, %xmm1
    orpd %xmm2, %xmm1
    movsd %xmm1, OFF_UMINUS(%rsp)

    .if \CLAMP == 1
    movsd OFF_UPLUS(%rsp), %xmm0
    maxsd OFF_SMALLDENS(%rsp), %xmm0
    movsd %xmm0, OFF_UPLUS(%rsp)
    movsd OFF_UMINUS(%rsp), %xmm0
    maxsd OFF_SMALLDENS(%rsp), %xmm0
    movsd %xmm0, OFF_UMINUS(%rsp)
    .endif
    .if \CLAMP == 2
    movsd OFF_UPLUS(%rsp), %xmm0
    maxsd OFF_SMALLPRES(%rsp), %xmm0
    movsd %xmm0, OFF_UPLUS(%rsp)
    movsd OFF_UMINUS(%rsp), %xmm0
    maxsd OFF_SMALLPRES(%rsp), %xmm0
    movsd %xmm0, OFF_UMINUS(%rsp)
    .endif

    movsd OFF_UPLUS(%rsp), %xmm0
    movsd %xmm0, \OFF(%rax)
    movsd OFF_UMINUS(%rsp), %xmm0
    movsd %xmm0, \OFF(%r11)
    .endm

spark_weno:
    sub $FRAME_SIZE, %rsp

    movsd %xmm0, OFF_SMALLDENS(%rsp)
    movsd %xmm1, OFF_SMALLPRES(%rsp)

    xor %r9, %r9

.Lloop_i:
    cmp %rdi, %r9
    jge .Ldone

    /* f = flat[i]; onemf = 1 - f */
    lea (%rdx,%r9,8), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, OFF_F(%rsp)
    movsd one_c(%rip), %xmm1
    subsd OFF_F(%rsp), %xmm1
    movsd %xmm1, OFF_ONEMF(%rsp)

    mov %r9, %rax
    imul $56, %rax, %rax
    lea (%rsi,%rax), %r10     /* base_q: points to cell i-2 block */
    lea (%rcx,%rax), %r11     /* out_qm: qm + i*56 */
    lea (%r8,%rax), %rax      /* out_qp: qp + i*56 */

    DOVAR 0, 1    /* density */
    DOVAR 8, 0    /* x-velocity */
    DOVAR 16, 0   /* y-velocity */
    DOVAR 24, 0   /* z-velocity */
    DOVAR 32, 2   /* pressure */
    DOVAR 40, 0   /* gamma */
    DOVAR 48, 0   /* internal energy */

    inc %r9
    jmp .Lloop_i

.Ldone:
    add $FRAME_SIZE, %rsp
    ret

    .size spark_weno, .-spark_weno
