/* spark_riemann: HLL/HLLC Riemann solver flux computation
 * SysV x86-64, AT&T syntax, SSE2/AVX, no AVX-512, no external calls.
 */

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann, @function

        /* local stack-slot offsets (relative to %rsp inside the loop body) */
        .equ CL,        0
        .equ CR,        8
        .equ SL_OFF,    16
        .equ SR_OFF,    24
        .equ QS_OFF,    32
        .equ PS_OFF,    40
        .equ UL0,       48
        .equ UL1,       56
        .equ UL2,       64
        .equ UL3,       72
        .equ UL4,       80
        .equ UR0,       88
        .equ UR1,       96
        .equ UR2,      104
        .equ UR3,      112
        .equ UR4,      120
        .equ FL0,      128
        .equ FL1,      136
        .equ FL2,      144
        .equ FL3,      152
        .equ FL4,      160
        .equ FR0,      168
        .equ FR1,      176
        .equ FR2,      184
        .equ FR3,      192
        .equ FR4,      200
        .equ US0,      208
        .equ US1,      216
        .equ US2,      224
        .equ US3,      232
        .equ US4,      240
        .equ NL_OFF,   248
        .equ NR_OFF,   256
        .equ DL_OFF,   264
        .equ DR_OFF,   272
        .equ FRAME_SIZE, 288

/* void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 * rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
 */
spark_riemann:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME_SIZE, %rsp

        vmovapd %xmm0, %xmm15          /* xmm15 = tiny (kept for whole fn) */

        mov     %rdx, %r12              /* L_ptr = qp + 56*f, f=0 -> qp */
        lea     56(%rsi), %r13          /* R_ptr = qm + 56*(f+1), f=0 -> qm+56 */
        mov     %r9, %r14                /* F_ptr = flux + 40*f */
        mov     %rcx, %rbx               /* shock_ptr = shock + 8*f */
        mov     %r8, %r15                /* hybrid flag */
        xor     %r11, %r11               /* f = 0 */

.Lloop:
        cmp     %rdi, %r11
        jg      .Lend

        /* ---- tiny checks ---- */
        vxorpd  %xmm14, %xmm14, %xmm14

        vmovsd  (%r12), %xmm0
        vcomisd %xmm14, %xmm0
        jbe     .Lskip_rL
        vcomisd %xmm15, %xmm0
        jae     .Lskip_rL
        jmp     .Lzero
.Lskip_rL:
        vmovsd  (%r13), %xmm0
        vcomisd %xmm14, %xmm0
        jbe     .Lskip_rR
        vcomisd %xmm15, %xmm0
        jae     .Lskip_rR
        jmp     .Lzero
.Lskip_rR:
        vmovsd  32(%r12), %xmm0
        vcomisd %xmm14, %xmm0
        jbe     .Lskip_pL
        vcomisd %xmm15, %xmm0
        jae     .Lskip_pL
        jmp     .Lzero
.Lskip_pL:
        vmovsd  32(%r13), %xmm0
        vcomisd %xmm14, %xmm0
        jbe     .Lskip_pR
        vcomisd %xmm15, %xmm0
        jae     .Lskip_pR
        jmp     .Lzero
.Lskip_pR:

        /* ---- cL, cR ---- */
        vmovsd  40(%r12), %xmm0        /* gL */
        vmovsd  32(%r12), %xmm1        /* pL */
        vmulsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r12), %xmm1          /* rL */
        vdivsd  %xmm1, %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, CL(%rsp)

        vmovsd  40(%r13), %xmm0        /* gR */
        vmovsd  32(%r13), %xmm1        /* pR */
        vmulsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r13), %xmm1          /* rR */
        vdivsd  %xmm1, %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, CR(%rsp)

        /* ---- SL, SR ---- */
        vmovsd  8(%r12), %xmm0
        vmovsd  CL(%rsp), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm2     /* uL-cL */
        vaddsd  %xmm1, %xmm0, %xmm3     /* uL+cL */

        vmovsd  8(%r13), %xmm0
        vmovsd  CR(%rsp), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm4     /* uR-cR */
        vaddsd  %xmm1, %xmm0, %xmm5     /* uR+cR */

        vminsd  %xmm4, %xmm2, %xmm2
        vmaxsd  %xmm5, %xmm3, %xmm3
        vmovsd  %xmm2, SL_OFF(%rsp)
        vmovsd  %xmm3, SR_OFF(%rsp)

        /* ---- left conserved + flux ---- */
        vmovsd  (%r12), %xmm0          /* rL */
        vmovsd  %xmm0, UL0(%rsp)
        vmovsd  8(%r12), %xmm1         /* uL */
        vmulsd  %xmm0, %xmm1, %xmm2
        vmovsd  %xmm2, UL1(%rsp)
        vmovsd  %xmm2, FL0(%rsp)
        vmovsd  16(%r12), %xmm3        /* vL */
        vmulsd  %xmm0, %xmm3, %xmm4
        vmovsd  %xmm4, UL2(%rsp)
        vmovsd  24(%r12), %xmm5        /* wL */
        vmulsd  %xmm0, %xmm5, %xmm6
        vmovsd  %xmm6, UL3(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm7
        vmulsd  %xmm3, %xmm3, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm5, %xmm5, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7     /* u2L */
        vmovsd  48(%r12), %xmm8         /* eL */
        vmulsd  %xmm0, %xmm7, %xmm7
        vmulsd  .Lhalf(%rip), %xmm7, %xmm7
        vaddsd  %xmm8, %xmm7, %xmm7     /* UL4 */
        vmovsd  %xmm7, UL4(%rsp)
        vmovsd  32(%r12), %xmm9         /* pL */
        vmulsd  %xmm1, %xmm2, %xmm10
        vaddsd  %xmm9, %xmm10, %xmm10   /* FL1 */
        vmovsd  %xmm10, FL1(%rsp)
        vmulsd  %xmm3, %xmm2, %xmm11
        vmovsd  %xmm11, FL2(%rsp)
        vmulsd  %xmm5, %xmm2, %xmm12
        vmovsd  %xmm12, FL3(%rsp)
        vaddsd  %xmm9, %xmm7, %xmm13     /* UL4+pL */
        vmulsd  %xmm1, %xmm13, %xmm13
        vmovsd  %xmm13, FL4(%rsp)

        /* ---- right conserved + flux ---- */
        vmovsd  (%r13), %xmm0
        vmovsd  %xmm0, UR0(%rsp)
        vmovsd  8(%r13), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm2
        vmovsd  %xmm2, UR1(%rsp)
        vmovsd  %xmm2, FR0(%rsp)
        vmovsd  16(%r13), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm4
        vmovsd  %xmm4, UR2(%rsp)
        vmovsd  24(%r13), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm6
        vmovsd  %xmm6, UR3(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm7
        vmulsd  %xmm3, %xmm3, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm5, %xmm5, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmovsd  48(%r13), %xmm8
        vmulsd  %xmm0, %xmm7, %xmm7
        vmulsd  .Lhalf(%rip), %xmm7, %xmm7
        vaddsd  %xmm8, %xmm7, %xmm7
        vmovsd  %xmm7, UR4(%rsp)
        vmovsd  32(%r13), %xmm9
        vmulsd  %xmm1, %xmm2, %xmm10
        vaddsd  %xmm9, %xmm10, %xmm10
        vmovsd  %xmm10, FR1(%rsp)
        vmulsd  %xmm3, %xmm2, %xmm11
        vmovsd  %xmm11, FR2(%rsp)
        vmulsd  %xmm5, %xmm2, %xmm12
        vmovsd  %xmm12, FR3(%rsp)
        vaddsd  %xmm9, %xmm7, %xmm13
        vmulsd  %xmm1, %xmm13, %xmm13
        vmovsd  %xmm13, FR4(%rsp)

        /* ---- hybrid shock check ---- */
        test    %r15, %r15
        jz      .Lhllc
        movq    (%rbx), %rax
        orq     8(%rbx), %rax
        test    %rax, %rax
        jz      .Lhllc
        jmp     .Lhybrid_shock

.Lhllc:
        vmovsd  SL_OFF(%rsp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0
        jae     .Lcopy_FL

        vmovsd  (%r13), %xmm0           /* rR */
        vmovsd  8(%r13), %xmm1          /* uR */
        vmovsd  SR_OFF(%rsp), %xmm2     /* SR */
        vsubsd  %xmm1, %xmm2, %xmm3     /* nR = SR-uR */
        vmovsd  %xmm3, NR_OFF(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4     /* rR*uR*nR */

        vmovsd  (%r12), %xmm5           /* rL */
        vmovsd  8(%r12), %xmm6          /* uL */
        vmovsd  SL_OFF(%rsp), %xmm7     /* SL */
        vsubsd  %xmm6, %xmm7, %xmm8     /* nL = SL-uL */
        vmovsd  %xmm8, NL_OFF(%rsp)
        vmulsd  %xmm6, %xmm5, %xmm9
        vmulsd  %xmm8, %xmm9, %xmm9     /* rL*uL*nL */

        vsubsd  %xmm9, %xmm4, %xmm4     /* term */

        vmovsd  32(%r12), %xmm10        /* pL */
        vmovsd  32(%r13), %xmm11        /* pR */
        vaddsd  %xmm10, %xmm4, %xmm4
        vsubsd  %xmm11, %xmm4, %xmm4    /* numerator */

        vmulsd  %xmm3, %xmm0, %xmm12    /* rR*nR */
        vmulsd  %xmm8, %xmm5, %xmm13    /* rL*nL */
        vsubsd  %xmm13, %xmm12, %xmm12  /* denom */

        vdivsd  %xmm12, %xmm4, %xmm4    /* qs */
        vmovsd  %xmm4, QS_OFF(%rsp)

        vsubsd  %xmm4, %xmm7, %xmm13    /* dL = SL-qs */
        vmovsd  %xmm13, DL_OFF(%rsp)
        vsubsd  %xmm4, %xmm2, %xmm13    /* dR = SR-qs */
        vmovsd  %xmm13, DR_OFF(%rsp)

        vsubsd  %xmm6, %xmm4, %xmm13    /* qs-uL */
        vmulsd  %xmm8, %xmm5, %xmm0     /* rL*nL */
        vmulsd  %xmm13, %xmm0, %xmm0    /* rL*nL*(qs-uL) */
        vaddsd  %xmm10, %xmm0, %xmm0    /* +pL = ps */
        vmovsd  %xmm0, PS_OFF(%rsp)

        vmovsd  QS_OFF(%rsp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0
        jae     .Lqs_nonneg
        vmovsd  SR_OFF(%rsp), %xmm0
        vcomisd %xmm1, %xmm0
        jae     .LSR_nonneg_qsneg
        jmp     .Lcopy_FR

.Lqs_nonneg:
        vmovsd  NL_OFF(%rsp), %xmm0
        vmovsd  DL_OFF(%rsp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm0     /* ratio */
        vmovsd  QS_OFF(%rsp), %xmm1
        vmovsd  UL0(%rsp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, US0(%rsp)
        vmulsd  %xmm1, %xmm2, %xmm3
        vmovsd  %xmm3, US1(%rsp)
        vmovsd  UL2(%rsp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, US2(%rsp)
        vmovsd  UL3(%rsp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, US3(%rsp)
        vmovsd  UL4(%rsp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  PS_OFF(%rsp), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3     /* ps*qs */
        vmovsd  32(%r12), %xmm4
        vmovsd  8(%r12), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4     /* pL*uL */
        vsubsd  %xmm4, %xmm3, %xmm3
        vmovsd  DL_OFF(%rsp), %xmm4
        vdivsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, US4(%rsp)
        vmovsd  SL_OFF(%rsp), %xmm0
        jmp     .Lfinal_with_FL_UL

.LSR_nonneg_qsneg:
        vmovsd  NR_OFF(%rsp), %xmm0
        vmovsd  DR_OFF(%rsp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  QS_OFF(%rsp), %xmm1
        vmovsd  UR0(%rsp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, US0(%rsp)
        vmulsd  %xmm1, %xmm2, %xmm3
        vmovsd  %xmm3, US1(%rsp)
        vmovsd  UR2(%rsp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, US2(%rsp)
        vmovsd  UR3(%rsp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, US3(%rsp)
        vmovsd  UR4(%rsp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  PS_OFF(%rsp), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  32(%r13), %xmm4
        vmovsd  8(%r13), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vmovsd  DR_OFF(%rsp), %xmm4
        vdivsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, US4(%rsp)
        vmovsd  SR_OFF(%rsp), %xmm0
        jmp     .Lfinal_with_FR_UR

.Lfinal_with_FL_UL:
        vmovsd  FL0(%rsp), %xmm1
        vmovsd  US0(%rsp), %xmm2
        vmovsd  UL0(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 0(%r14)

        vmovsd  FL1(%rsp), %xmm1
        vmovsd  US1(%rsp), %xmm2
        vmovsd  UL1(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 8(%r14)

        vmovsd  FL2(%rsp), %xmm1
        vmovsd  US2(%rsp), %xmm2
        vmovsd  UL2(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 16(%r14)

        vmovsd  FL3(%rsp), %xmm1
        vmovsd  US3(%rsp), %xmm2
        vmovsd  UL3(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 24(%r14)

        vmovsd  FL4(%rsp), %xmm1
        vmovsd  US4(%rsp), %xmm2
        vmovsd  UL4(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r14)
        jmp     .Lnext

.Lfinal_with_FR_UR:
        vmovsd  FR0(%rsp), %xmm1
        vmovsd  US0(%rsp), %xmm2
        vmovsd  UR0(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 0(%r14)

        vmovsd  FR1(%rsp), %xmm1
        vmovsd  US1(%rsp), %xmm2
        vmovsd  UR1(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 8(%r14)

        vmovsd  FR2(%rsp), %xmm1
        vmovsd  US2(%rsp), %xmm2
        vmovsd  UR2(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 16(%r14)

        vmovsd  FR3(%rsp), %xmm1
        vmovsd  US3(%rsp), %xmm2
        vmovsd  UR3(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 24(%r14)

        vmovsd  FR4(%rsp), %xmm1
        vmovsd  US4(%rsp), %xmm2
        vmovsd  UR4(%rsp), %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r14)
        jmp     .Lnext

.Lhybrid_shock:
        vmovsd  SR_OFF(%rsp), %xmm1
        vmovsd  SL_OFF(%rsp), %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm0
        ja      .Lcopy_FL
        vcomisd %xmm2, %xmm1
        jb      .Lcopy_FR

        vsubsd  %xmm0, %xmm1, %xmm3     /* denom = SR-SL */
        vmulsd  %xmm0, %xmm1, %xmm4     /* SRSL */

        vmovsd  FL0(%rsp), %xmm5
        vmovsd  FR0(%rsp), %xmm6
        vmovsd  UR0(%rsp), %xmm7
        vmovsd  UL0(%rsp), %xmm8
        vmulsd  %xmm5, %xmm1, %xmm9
        vmulsd  %xmm6, %xmm0, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9
        vsubsd  %xmm8, %xmm7, %xmm11
        vmulsd  %xmm11, %xmm4, %xmm11
        vaddsd  %xmm11, %xmm9, %xmm9
        vdivsd  %xmm3, %xmm9, %xmm9
        vmovsd  %xmm9, 0(%r14)

        vmovsd  FL1(%rsp), %xmm5
        vmovsd  FR1(%rsp), %xmm6
        vmovsd  UR1(%rsp), %xmm7
        vmovsd  UL1(%rsp), %xmm8
        vmulsd  %xmm5, %xmm1, %xmm9
        vmulsd  %xmm6, %xmm0, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9
        vsubsd  %xmm8, %xmm7, %xmm11
        vmulsd  %xmm11, %xmm4, %xmm11
        vaddsd  %xmm11, %xmm9, %xmm9
        vdivsd  %xmm3, %xmm9, %xmm9
        vmovsd  %xmm9, 8(%r14)

        vmovsd  FL2(%rsp), %xmm5
        vmovsd  FR2(%rsp), %xmm6
        vmovsd  UR2(%rsp), %xmm7
        vmovsd  UL2(%rsp), %xmm8
        vmulsd  %xmm5, %xmm1, %xmm9
        vmulsd  %xmm6, %xmm0, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9
        vsubsd  %xmm8, %xmm7, %xmm11
        vmulsd  %xmm11, %xmm4, %xmm11
        vaddsd  %xmm11, %xmm9, %xmm9
        vdivsd  %xmm3, %xmm9, %xmm9
        vmovsd  %xmm9, 16(%r14)

        vmovsd  FL3(%rsp), %xmm5
        vmovsd  FR3(%rsp), %xmm6
        vmovsd  UR3(%rsp), %xmm7
        vmovsd  UL3(%rsp), %xmm8
        vmulsd  %xmm5, %xmm1, %xmm9
        vmulsd  %xmm6, %xmm0, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9
        vsubsd  %xmm8, %xmm7, %xmm11
        vmulsd  %xmm11, %xmm4, %xmm11
        vaddsd  %xmm11, %xmm9, %xmm9
        vdivsd  %xmm3, %xmm9, %xmm9
        vmovsd  %xmm9, 24(%r14)

        vmovsd  FL4(%rsp), %xmm5
        vmovsd  FR4(%rsp), %xmm6
        vmovsd  UR4(%rsp), %xmm7
        vmovsd  UL4(%rsp), %xmm8
        vmulsd  %xmm5, %xmm1, %xmm9
        vmulsd  %xmm6, %xmm0, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9
        vsubsd  %xmm8, %xmm7, %xmm11
        vmulsd  %xmm11, %xmm4, %xmm11
        vaddsd  %xmm11, %xmm9, %xmm9
        vdivsd  %xmm3, %xmm9, %xmm9
        vmovsd  %xmm9, 32(%r14)
        jmp     .Lnext

.Lcopy_FL:
        vmovsd  FL0(%rsp), %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  FL1(%rsp), %xmm0
        vmovsd  %xmm0, 8(%r14)
        vmovsd  FL2(%rsp), %xmm0
        vmovsd  %xmm0, 16(%r14)
        vmovsd  FL3(%rsp), %xmm0
        vmovsd  %xmm0, 24(%r14)
        vmovsd  FL4(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lnext

.Lcopy_FR:
        vmovsd  FR0(%rsp), %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  FR1(%rsp), %xmm0
        vmovsd  %xmm0, 8(%r14)
        vmovsd  FR2(%rsp), %xmm0
        vmovsd  %xmm0, 16(%r14)
        vmovsd  FR3(%rsp), %xmm0
        vmovsd  %xmm0, 24(%r14)
        vmovsd  FR4(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lnext

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  %xmm0, 8(%r14)
        vmovsd  %xmm0, 16(%r14)
        vmovsd  %xmm0, 24(%r14)
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lnext

.Lnext:
        add     $56, %r12
        add     $56, %r13
        add     $40, %r14
        add     $8, %rbx
        inc     %r11
        jmp     .Lloop

.Lend:
        add     $FRAME_SIZE, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size spark_riemann, .-spark_riemann
