/* x86-64 implementation of spark_riemann
   GNU as, AT&T syntax, System V AMD64 ABI
   args: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        /* stack layout (from rsp):
             0   .. 32   UL[5]
            40   .. 72   UR[5]
            80   ..112   FL[5]
           120   ..152   FR[5]
           160   ..192   US[5]                                             */
        subq    $208, %rsp
        movsd   %xmm0, %xmm15              /* xmm15 = tiny                */
        movsd   .Lhalf(%rip), %xmm13       /* xmm13 = 0.5                 */
        addq    $56, %rsi                  /* R = qm+7*(f+1) for f = 0    */
        incq    %rdi                       /* loop counter = n+1          */

        .p2align 4
.Lloop:
        xorpd   %xmm14, %xmm14             /* xmm14 = 0.0                 */
        /* 0.5 must be re-established every iteration: the qs code stores
           'ps' into xmm13, so it is not a preserved constant.             */
        movsd   .Lhalf(%rip), %xmm13

        /* ---- primitives ------------------------------------------------ */
        movsd   (%rdx), %xmm1              /* rL                          */
        movsd   8(%rdx), %xmm2             /* uL                          */
        movsd   32(%rdx), %xmm3            /* pL                          */
        movsd   (%rsi), %xmm4              /* rR                          */
        movsd   8(%rsi), %xmm5             /* uR                          */
        movsd   32(%rsi), %xmm6            /* pR                          */

        /* ---- tiny guard: F = 0 if any of rL,rR,pL,pR is in (0,tiny) ---- */
        ucomisd %xmm15, %xmm1
        jae     1f
        ucomisd %xmm14, %xmm1
        ja      .Lzero
1:
        ucomisd %xmm15, %xmm4
        jae     2f
        ucomisd %xmm14, %xmm4
        ja      .Lzero
2:
        ucomisd %xmm15, %xmm3
        jae     3f
        ucomisd %xmm14, %xmm3
        ja      .Lzero
3:
        ucomisd %xmm15, %xmm6
        jae     4f
        ucomisd %xmm14, %xmm6
        ja      .Lzero
4:

        /* ---- sound speeds cL, cR -------------------------------------- */
        movsd   40(%rdx), %xmm7            /* gammaL                      */
        mulsd   %xmm3, %xmm7               /* gammaL*pL                   */
        divsd   %xmm1, %xmm7               /* /rL                         */
        sqrtsd  %xmm7, %xmm7               /* cL                          */
        movsd   40(%rsi), %xmm8            /* gammaR                      */
        mulsd   %xmm6, %xmm8
        divsd   %xmm4, %xmm8
        sqrtsd  %xmm8, %xmm8               /* cR                          */

        /* ---- SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) ----------- */
        movapd  %xmm2, %xmm9
        subsd   %xmm7, %xmm9               /* uL-cL                       */
        movapd  %xmm5, %xmm10
        subsd   %xmm8, %xmm10              /* uR-cR                       */
        minsd   %xmm10, %xmm9              /* SL                          */
        movapd  %xmm2, %xmm11
        addsd   %xmm7, %xmm11              /* uL+cL                       */
        movapd  %xmm5, %xmm12
        addsd   %xmm8, %xmm12              /* uR+cR                       */
        maxsd   %xmm12, %xmm11             /* SR                          */
        movapd  %xmm11, %xmm10             /* SR in xmm10                 */

        /* ---- UL -------------------------------------------------------- */
        movsd   8(%rdx), %xmm7
        mulsd   %xmm7, %xmm7
        movsd   16(%rdx), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   24(%rdx), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7               /* u2L                         */
        movsd   .Lhalf(%rip), %xmm8        /* 0.5 (fresh load!)           */
        mulsd   %xmm1, %xmm8               /* 0.5*rL                      */
        mulsd   %xmm7, %xmm8               /* 0.5*rL*u2L                  */
        addsd   48(%rdx), %xmm8            /* + L[RHOE]                   */
        movsd   %xmm8, 32(%rsp)            /* UL[4]                       */
        movsd   %xmm1, (%rsp)              /* UL[0] = rL                  */
        movapd  %xmm1, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 8(%rsp)             /* UL[1] = rL*uL               */
        movsd   16(%rdx), %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 16(%rsp)            /* UL[2]                       */
        movsd   24(%rdx), %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 24(%rsp)            /* UL[3]                       */

        /* ---- FL -------------------------------------------------------- */
        movsd   8(%rsp), %xmm7
        movsd   %xmm7, 80(%rsp)            /* FL[0] = rL*uL               */
        mulsd   %xmm2, %xmm7
        addsd   %xmm3, %xmm7
        movsd   %xmm7, 88(%rsp)            /* FL[1] = FL[0]*uL + pL       */
        movsd   80(%rsp), %xmm7
        mulsd   16(%rdx), %xmm7
        movsd   %xmm7, 96(%rsp)            /* FL[2]                       */
        movsd   80(%rsp), %xmm7
        mulsd   24(%rdx), %xmm7
        movsd   %xmm7, 104(%rsp)           /* FL[3]                       */
        movsd   32(%rsp), %xmm7
        addsd   %xmm3, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 112(%rsp)           /* FL[4]                       */

        /* ---- UR -------------------------------------------------------- */
        movsd   %xmm4, 40(%rsp)            /* UR[0] = rR                  */
        movapd  %xmm4, %xmm7
        mulsd   %xmm5, %xmm7
        movsd   %xmm7, 48(%rsp)            /* UR[1] = rR*uR               */
        movsd   16(%rsi), %xmm7
        mulsd   %xmm4, %xmm7
        movsd   %xmm7, 56(%rsp)            /* UR[2]                       */
        movsd   24(%rsi), %xmm7
        mulsd   %xmm4, %xmm7
        movsd   %xmm7, 64(%rsp)            /* UR[3]                       */
        movsd   8(%rsi), %xmm7
        mulsd   %xmm7, %xmm7
        movsd   16(%rsi), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   24(%rsi), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7               /* u2R                         */
        movsd   .Lhalf(%rip), %xmm8        /* 0.5 (fresh load!)           */
        mulsd   %xmm4, %xmm8               /* 0.5*rR                      */
        mulsd   %xmm7, %xmm8               /* 0.5*rR*u2R                  */
        addsd   48(%rsi), %xmm8            /* + R[RHOE]                   */
        movsd   %xmm8, 72(%rsp)            /* UR[4]                       */

        /* ---- FR -------------------------------------------------------- */
        movsd   48(%rsp), %xmm7
        movsd   %xmm7, 120(%rsp)           /* FR[0] = rR*uR               */
        mulsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 128(%rsp)           /* FR[1] = FR[0]*uR + pR       */
        movsd   120(%rsp), %xmm7
        mulsd   16(%rsi), %xmm7
        movsd   %xmm7, 136(%rsp)           /* FR[2]                       */
        movsd   120(%rsp), %xmm7
        mulsd   24(%rsi), %xmm7
        movsd   %xmm7, 144(%rsp)           /* FR[3]                       */
        movsd   72(%rsp), %xmm7
        addsd   %xmm6, %xmm7
        mulsd   %xmm5, %xmm7
        movsd   %xmm7, 152(%rsp)           /* FR[4]                       */

        /* ---- hybrid && (shock[f] || shock[f+1]) ------------------------ */
        testq   %r8, %r8
        jz      .Lnohyb
        cmpq    $0, (%rcx)
        jne     .Lhybrid
        cmpq    $0, 8(%rcx)
        jne     .Lhybrid
.Lnohyb:

        /* ---- if (SL >= 0.0) F = FL ------------------------------------ */
        ucomisd %xmm14, %xmm9
        jae     .LcopyFL

        /* ---- qs ------------------------------------------------------- */
        movapd  %xmm9, %xmm7
        subsd   %xmm2, %xmm7               /* nL = SL-uL                  */
        movapd  %xmm10, %xmm8
        subsd   %xmm5, %xmm8               /* nR = SR-uR                  */
        movapd  %xmm4, %xmm11
        mulsd   %xmm5, %xmm11              /* rR*uR                       */
        mulsd   %xmm8, %xmm11              /* rR*uR*(SR-uR)               */
        movapd  %xmm1, %xmm12
        mulsd   %xmm2, %xmm12              /* rL*uL                       */
        mulsd   %xmm7, %xmm12              /* rL*uL*(SL-uL)               */
        subsd   %xmm12, %xmm11
        addsd   %xmm3, %xmm11
        subsd   %xmm6, %xmm11              /* numerator                   */
        movapd  %xmm4, %xmm12
        mulsd   %xmm8, %xmm12              /* rR*(SR-uR)                  */
        movapd  %xmm1, %xmm0
        mulsd   %xmm7, %xmm0               /* rL*(SL-uL)                  */
        subsd   %xmm0, %xmm12              /* denominator                 */
        divsd   %xmm12, %xmm11             /* qs                          */
        movapd  %xmm11, %xmm0              /* qs in xmm0                  */

        /* ---- ps = rL*nL*(qs-uL) + pL, dL = SL-qs, dR = SR-qs ---------- */
        movapd  %xmm1, %xmm13
        mulsd   %xmm7, %xmm13              /* rL*nL                       */
        movapd  %xmm0, %xmm12
        subsd   %xmm2, %xmm12              /* qs-uL                       */
        mulsd   %xmm12, %xmm13
        addsd   %xmm3, %xmm13              /* ps                          */
        movapd  %xmm9, %xmm11
        subsd   %xmm0, %xmm11              /* dL                          */
        movapd  %xmm10, %xmm12
        subsd   %xmm0, %xmm12              /* dR                          */

        /* ---- if (qs >= 0) ... else if (SR >= 0) ... else F = FR ------- */
        ucomisd %xmm14, %xmm0
        jae     .Lqspos
        ucomisd %xmm14, %xmm10
        jae     .Lsrpos
        jmp     .LcopyFR

.Lqspos:
        /* S = SL, U = UL, FF = FL */
        movsd   (%rsp), %xmm1              /* UL[0]                       */
        mulsd   %xmm7, %xmm1
        divsd   %xmm11, %xmm1
        movsd   %xmm1, 160(%rsp)           /* US[0] = UL[0]*nL/dL         */
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 168(%rsp)           /* US[1] = US[0]*qs            */
        movsd   16(%rsp), %xmm1            /* UL[2]                       */
        mulsd   %xmm7, %xmm1
        divsd   %xmm11, %xmm1
        movsd   %xmm1, 176(%rsp)           /* US[2]                       */
        movsd   24(%rsp), %xmm1            /* UL[3]                       */
        mulsd   %xmm7, %xmm1
        divsd   %xmm11, %xmm1
        movsd   %xmm1, 184(%rsp)           /* US[3]                       */
        movsd   32(%rsp), %xmm1            /* UL[4]                       */
        mulsd   %xmm7, %xmm1
        divsd   %xmm11, %xmm1              /* UL[4]*nL/dL                 */
        movapd  %xmm13, %xmm4              /* ps                          */
        mulsd   %xmm0, %xmm4               /* ps*qs                       */
        movapd  %xmm3, %xmm5               /* pL                          */
        mulsd   %xmm2, %xmm5               /* pL*uL                       */
        subsd   %xmm5, %xmm4
        divsd   %xmm11, %xmm4
        addsd   %xmm4, %xmm1
        movsd   %xmm1, 192(%rsp)           /* US[4]                       */
        movapd  %xmm9, %xmm8               /* S = SL                      */
        leaq    80(%rsp), %r10             /* FF = FL                     */
        movq    %rsp, %r11                 /* U = UL                      */
        leaq    160(%rsp), %rax            /* US                          */
        jmp     .Lfinal

.Lsrpos:
        /* S = SR, U = UR, FF = FR */
        movsd   40(%rsp), %xmm1            /* UR[0]                       */
        mulsd   %xmm8, %xmm1
        divsd   %xmm12, %xmm1
        movsd   %xmm1, 160(%rsp)           /* US[0] = UR[0]*nR/dR         */
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 168(%rsp)           /* US[1] = US[0]*qs            */
        movsd   56(%rsp), %xmm1            /* UR[2]                       */
        mulsd   %xmm8, %xmm1
        divsd   %xmm12, %xmm1
        movsd   %xmm1, 176(%rsp)           /* US[2]                       */
        movsd   64(%rsp), %xmm1            /* UR[3]                       */
        mulsd   %xmm8, %xmm1
        divsd   %xmm12, %xmm1
        movsd   %xmm1, 184(%rsp)           /* US[3]                       */
        movsd   72(%rsp), %xmm1            /* UR[4]                       */
        mulsd   %xmm8, %xmm1
        divsd   %xmm12, %xmm1              /* UR[4]*nR/dR                 */
        movapd  %xmm13, %xmm4              /* ps                          */
        mulsd   %xmm0, %xmm4               /* ps*qs                       */
        movapd  %xmm5, %xmm11              /* uR                          */
        mulsd   %xmm6, %xmm11              /* pR*uR                       */
        subsd   %xmm11, %xmm4
        divsd   %xmm12, %xmm4
        addsd   %xmm4, %xmm1
        movsd   %xmm1, 192(%rsp)           /* US[4]                       */
        movapd  %xmm10, %xmm8              /* S = SR                      */
        leaq    120(%rsp), %r10            /* FF = FR                     */
        leaq    40(%rsp), %r11             /* U = UR                      */
        leaq    160(%rsp), %rax            /* US                          */
        jmp     .Lfinal

        /* ---- F[v] = FF[v] + S*(US[v] - U[v]) -------------------------- */
        .p2align 4
.Lfinal:
        movsd   (%rax), %xmm1
        subsd   (%r11), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   (%r10), %xmm1
        movsd   %xmm1, (%r9)

        movsd   8(%rax), %xmm1
        subsd   8(%r11), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   8(%r10), %xmm1
        movsd   %xmm1, 8(%r9)

        movsd   16(%rax), %xmm1
        subsd   16(%r11), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   16(%r10), %xmm1
        movsd   %xmm1, 16(%r9)

        movsd   24(%rax), %xmm1
        subsd   24(%r11), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   24(%r10), %xmm1
        movsd   %xmm1, 24(%r9)

        movsd   32(%rax), %xmm1
        subsd   32(%r11), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   32(%r10), %xmm1
        movsd   %xmm1, 32(%r9)
        jmp     .Lnext

        /* ---- copy FL or FR to F --------------------------------------- */
        .p2align 4
.LcopyFL:
        leaq    80(%rsp), %r10
        jmp     .Lcopy
.LcopyFR:
        leaq    120(%rsp), %r10
.Lcopy:
        movsd   (%r10), %xmm1
        movsd   %xmm1, (%r9)
        movsd   8(%r10), %xmm1
        movsd   %xmm1, 8(%r9)
        movsd   16(%r10), %xmm1
        movsd   %xmm1, 16(%r9)
        movsd   24(%r10), %xmm1
        movsd   %xmm1, 24(%r9)
        movsd   32(%r10), %xmm1
        movsd   %xmm1, 32(%r9)
        jmp     .Lnext

        /* ---- hybrid shock path ---------------------------------------- */
        .p2align 4
.Lhybrid:
        ucomisd %xmm14, %xmm9              /* if (SL > 0.0) F = FL        */
        ja      .LcopyFL
        ucomisd %xmm14, %xmm10             /* else if (SR < 0.0) F = FR   */
        jb      .LcopyFR
        /* HLL: F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v]))/(SR-SL) */
        movapd  %xmm10, %xmm7
        subsd   %xmm9, %xmm7               /* SR-SL                       */
        movapd  %xmm10, %xmm8
        mulsd   %xmm9, %xmm8               /* SR*SL                       */

        /* v = 0 */
        movsd   80(%rsp), %xmm1            /* FL[0]                       */
        mulsd   %xmm10, %xmm1
        movsd   120(%rsp), %xmm2           /* FR[0]                       */
        mulsd   %xmm9, %xmm2
        subsd   %xmm2, %xmm1
        movsd   40(%rsp), %xmm2            /* UR[0]                       */
        subsd   (%rsp), %xmm2              /* UR[0]-UL[0]                 */
        mulsd   %xmm8, %xmm2
        addsd   %xmm2, %xmm1
        divsd   %xmm7, %xmm1
        movsd   %xmm1, (%r9)

        /* v = 1 */
        movsd   88(%rsp), %xmm1
        mulsd   %xmm10, %xmm1
        movsd   128(%rsp), %xmm2
        mulsd   %xmm9, %xmm2
        subsd   %xmm2, %xmm1
        movsd   48(%rsp), %xmm2
        subsd   8(%rsp), %xmm2
        mulsd   %xmm8, %xmm2
        addsd   %xmm2, %xmm1
        divsd   %xmm7, %xmm1
        movsd   %xmm1, 8(%r9)

        /* v = 2 */
        movsd   96(%rsp), %xmm1
        mulsd   %xmm10, %xmm1
        movsd   136(%rsp), %xmm2
        mulsd   %xmm9, %xmm2
        subsd   %xmm2, %xmm1
        movsd   56(%rsp), %xmm2
        subsd   16(%rsp), %xmm2
        mulsd   %xmm8, %xmm2
        addsd   %xmm2, %xmm1
        divsd   %xmm7, %xmm1
        movsd   %xmm1, 16(%r9)

        /* v = 3 */
        movsd   104(%rsp), %xmm1
        mulsd   %xmm10, %xmm1
        movsd   144(%rsp), %xmm2
        mulsd   %xmm9, %xmm2
        subsd   %xmm2, %xmm1
        movsd   64(%rsp), %xmm2
        subsd   24(%rsp), %xmm2
        mulsd   %xmm8, %xmm2
        addsd   %xmm2, %xmm1
        divsd   %xmm7, %xmm1
        movsd   %xmm1, 24(%r9)

        /* v = 4 */
        movsd   112(%rsp), %xmm1
        mulsd   %xmm10, %xmm1
        movsd   152(%rsp), %xmm2
        mulsd   %xmm9, %xmm2
        subsd   %xmm2, %xmm1
        movsd   72(%rsp), %xmm2
        subsd   32(%rsp), %xmm2
        mulsd   %xmm8, %xmm2
        addsd   %xmm2, %xmm1
        divsd   %xmm7, %xmm1
        movsd   %xmm1, 32(%r9)
        jmp     .Lnext

        /* ---- F = 0 ---------------------------------------------------- */
        .p2align 4
.Lzero:
        movsd   %xmm14, (%r9)
        movsd   %xmm14, 8(%r9)
        movsd   %xmm14, 16(%r9)
        movsd   %xmm14, 24(%r9)
        movsd   %xmm14, 32(%r9)

        /* ---- next face ----------------------------------------------- */
.Lnext:
        addq    $56, %rdx                  /* L += 7 cells                */
        addq    $56, %rsi                  /* R += 7 cells                */
        addq    $40, %r9                   /* F += 5 doubles              */
        addq    $8, %rcx                   /* shock index                 */
        decq    %rdi
        jne     .Lloop

        addq    $208, %rsp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.Lhalf: .double 0.5
