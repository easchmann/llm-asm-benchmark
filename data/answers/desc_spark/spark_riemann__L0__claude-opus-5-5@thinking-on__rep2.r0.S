# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# Arguments:
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
#   xmm0 = tiny, r9 = flux
#
# Stack scratch (per face):
#   0(%rsp)   UL[5]
#   40(%rsp)  UR[5]
#   80(%rsp)  FL[5]
#   120(%rsp) FR[5]

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        subq    $216, %rsp
        movapd  %xmm0, %xmm15           # tiny
        xorpd   %xmm14, %xmm14          # 0.0
        movsd   .Lhalf(%rip), %xmm13    # 0.5
        addq    $56, %rsi               # R = qm + 7*(f+1)
        xorl    %eax, %eax              # f = 0

.Lloop:
        movsd   0(%rdx), %xmm0          # rL
        movsd   8(%rdx), %xmm1          # uL
        movsd   32(%rdx), %xmm2         # pL
        movsd   0(%rsi), %xmm3          # rR
        movsd   8(%rsi), %xmm4          # uR
        movsd   32(%rsi), %xmm5         # pR

        # tiny checks: (x < tiny && x > 0)
        ucomisd %xmm0, %xmm15
        jbe     1f
        ucomisd %xmm14, %xmm0
        ja      .Lzero
1:
        ucomisd %xmm3, %xmm15
        jbe     2f
        ucomisd %xmm14, %xmm3
        ja      .Lzero
2:
        ucomisd %xmm2, %xmm15
        jbe     3f
        ucomisd %xmm14, %xmm2
        ja      .Lzero
3:
        ucomisd %xmm5, %xmm15
        jbe     4f
        ucomisd %xmm14, %xmm5
        ja      .Lzero
4:
        # cL = sqrt(gL*pL/rL)
        movsd   40(%rdx), %xmm8
        mulsd   %xmm2, %xmm8
        divsd   %xmm0, %xmm8
        sqrtsd  %xmm8, %xmm8
        # cR = sqrt(gR*pR/rR)
        movsd   40(%rsi), %xmm9
        mulsd   %xmm5, %xmm9
        divsd   %xmm3, %xmm9
        sqrtsd  %xmm9, %xmm9
        # SL = min(uL-cL, uR-cR)
        movapd  %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        movapd  %xmm4, %xmm10
        subsd   %xmm9, %xmm10
        minsd   %xmm10, %xmm6
        # SR = max(uL+cL, uR+cR)
        movapd  %xmm1, %xmm7
        addsd   %xmm8, %xmm7
        movapd  %xmm4, %xmm11
        addsd   %xmm9, %xmm11
        maxsd   %xmm11, %xmm7

        # ---- left state ----
        movsd   %xmm0, 0(%rsp)                  # UL0
        movapd  %xmm0, %xmm8
        mulsd   8(%rdx), %xmm8
        movsd   %xmm8, 8(%rsp)                  # UL1
        movapd  %xmm0, %xmm8
        mulsd   16(%rdx), %xmm8
        movsd   %xmm8, 16(%rsp)                 # UL2
        movapd  %xmm0, %xmm8
        mulsd   24(%rdx), %xmm8
        movsd   %xmm8, 24(%rsp)                 # UL3
        movsd   8(%rdx), %xmm8
        mulsd   %xmm8, %xmm8
        movsd   16(%rdx), %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        movsd   24(%rdx), %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8                    # u2L
        movapd  %xmm13, %xmm9
        mulsd   %xmm0, %xmm9
        mulsd   %xmm8, %xmm9
        addsd   48(%rdx), %xmm9                 # UL4
        movsd   %xmm9, 32(%rsp)
        movapd  %xmm0, %xmm10
        mulsd   %xmm1, %xmm10                   # FL0
        movsd   %xmm10, 80(%rsp)
        movapd  %xmm10, %xmm11
        mulsd   %xmm1, %xmm11
        addsd   %xmm2, %xmm11
        movsd   %xmm11, 88(%rsp)                # FL1
        movapd  %xmm10, %xmm11
        mulsd   16(%rdx), %xmm11
        movsd   %xmm11, 96(%rsp)                # FL2
        movapd  %xmm10, %xmm11
        mulsd   24(%rdx), %xmm11
        movsd   %xmm11, 104(%rsp)               # FL3
        addsd   %xmm2, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 112(%rsp)                # FL4

        # ---- right state ----
        movsd   %xmm3, 40(%rsp)                 # UR0
        movapd  %xmm3, %xmm8
        mulsd   8(%rsi), %xmm8
        movsd   %xmm8, 48(%rsp)                 # UR1
        movapd  %xmm3, %xmm8
        mulsd   16(%rsi), %xmm8
        movsd   %xmm8, 56(%rsp)                 # UR2
        movapd  %xmm3, %xmm8
        mulsd   24(%rsi), %xmm8
        movsd   %xmm8, 64(%rsp)                 # UR3
        movsd   8(%rsi), %xmm8
        mulsd   %xmm8, %xmm8
        movsd   16(%rsi), %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        movsd   24(%rsi), %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8                    # u2R
        movapd  %xmm13, %xmm9
        mulsd   %xmm3, %xmm9
        mulsd   %xmm8, %xmm9
        addsd   48(%rsi), %xmm9                 # UR4
        movsd   %xmm9, 72(%rsp)
        movapd  %xmm3, %xmm10
        mulsd   %xmm4, %xmm10                   # FR0
        movsd   %xmm10, 120(%rsp)
        movapd  %xmm10, %xmm11
        mulsd   %xmm4, %xmm11
        addsd   %xmm5, %xmm11
        movsd   %xmm11, 128(%rsp)               # FR1
        movapd  %xmm10, %xmm11
        mulsd   16(%rsi), %xmm11
        movsd   %xmm11, 136(%rsp)               # FR2
        movapd  %xmm10, %xmm11
        mulsd   24(%rsi), %xmm11
        movsd   %xmm11, 144(%rsp)               # FR3
        addsd   %xmm5, %xmm9
        mulsd   %xmm4, %xmm9
        movsd   %xmm9, 152(%rsp)                # FR4

        # ---- hybrid HLL? ----
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx)
        jne     .Lhll
        cmpq    $0, 8(%rcx)
        je      .Lhllc
.Lhll:
        ucomisd %xmm14, %xmm6           # SL > 0
        ja      .LcopyFL
        ucomisd %xmm7, %xmm14           # 0 > SR
        ja      .LcopyFR
        movapd  %xmm7, %xmm8
        subsd   %xmm6, %xmm8            # SR - SL
        movapd  %xmm7, %xmm9
        mulsd   %xmm6, %xmm9            # SR * SL
        xorl    %r10d, %r10d
5:
        movapd  %xmm7, %xmm10
        mulsd   80(%rsp,%r10), %xmm10
        movapd  %xmm6, %xmm11
        mulsd   120(%rsp,%r10), %xmm11
        subsd   %xmm11, %xmm10
        movsd   40(%rsp,%r10), %xmm11
        subsd   0(%rsp,%r10), %xmm11
        mulsd   %xmm9, %xmm11
        addsd   %xmm11, %xmm10
        divsd   %xmm8, %xmm10
        movsd   %xmm10, (%r9,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jne     5b
        jmp     .Lnext

.Lhllc:
        ucomisd %xmm14, %xmm6           # SL >= 0
        jae     .LcopyFL
        movapd  %xmm6, %xmm8
        subsd   %xmm1, %xmm8            # nL
        movapd  %xmm7, %xmm9
        subsd   %xmm4, %xmm9            # nR
        # numerator
        movapd  %xmm3, %xmm10
        mulsd   %xmm4, %xmm10
        mulsd   %xmm9, %xmm10
        movapd  %xmm0, %xmm11
        mulsd   %xmm1, %xmm11
        mulsd   %xmm8, %xmm11
        subsd   %xmm11, %xmm10
        addsd   %xmm2, %xmm10
        subsd   %xmm5, %xmm10
        # denominator
        movapd  %xmm3, %xmm11
        mulsd   %xmm9, %xmm11
        movapd  %xmm0, %xmm12
        mulsd   %xmm8, %xmm12
        subsd   %xmm12, %xmm11
        divsd   %xmm11, %xmm10          # qs
        # ps = rL*nL*(qs-uL) + pL ; then ps*qs
        movapd  %xmm0, %xmm11
        mulsd   %xmm8, %xmm11
        movapd  %xmm10, %xmm12
        subsd   %xmm1, %xmm12
        mulsd   %xmm12, %xmm11
        addsd   %xmm2, %xmm11
        mulsd   %xmm10, %xmm11          # ps*qs

        ucomisd %xmm14, %xmm10          # qs >= 0
        jae     .Lleft
        ucomisd %xmm14, %xmm7           # SR >= 0
        jae     .Lright
        jmp     .LcopyFR

.Lleft:
        movapd  %xmm6, %xmm12           # S = SL
        movapd  %xmm6, %xmm9
        subsd   %xmm10, %xmm9           # dL
        mulsd   %xmm1, %xmm2            # pL*uL
        leaq    0(%rsp), %r10
        leaq    80(%rsp), %r11
        jmp     .Lstar
.Lright:
        movapd  %xmm7, %xmm12           # S = SR
        movapd  %xmm9, %xmm8            # n = nR
        movapd  %xmm7, %xmm9
        subsd   %xmm10, %xmm9           # dR
        movapd  %xmm5, %xmm2
        mulsd   %xmm4, %xmm2            # pR*uR
        leaq    40(%rsp), %r10
        leaq    120(%rsp), %r11
.Lstar:
        # xmm8=n, xmm9=d, xmm10=qs, xmm11=ps*qs, xmm2=p*u, xmm12=S
        movsd   0(%r10), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   %xmm9, %xmm0            # US0
        movapd  %xmm0, %xmm3
        subsd   0(%r10), %xmm3
        mulsd   %xmm12, %xmm3
        addsd   0(%r11), %xmm3
        movsd   %xmm3, 0(%r9)

        movapd  %xmm0, %xmm3
        mulsd   %xmm10, %xmm3           # US1
        subsd   8(%r10), %xmm3
        mulsd   %xmm12, %xmm3
        addsd   8(%r11), %xmm3
        movsd   %xmm3, 8(%r9)

        movsd   16(%r10), %xmm3
        mulsd   %xmm8, %xmm3
        divsd   %xmm9, %xmm3            # US2
        subsd   16(%r10), %xmm3
        mulsd   %xmm12, %xmm3
        addsd   16(%r11), %xmm3
        movsd   %xmm3, 16(%r9)

        movsd   24(%r10), %xmm3
        mulsd   %xmm8, %xmm3
        divsd   %xmm9, %xmm3            # US3
        subsd   24(%r10), %xmm3
        mulsd   %xmm12, %xmm3
        addsd   24(%r11), %xmm3
        movsd   %xmm3, 24(%r9)

        movsd   32(%r10), %xmm3
        mulsd   %xmm8, %xmm3
        divsd   %xmm9, %xmm3
        movapd  %xmm11, %xmm4
        subsd   %xmm2, %xmm4
        divsd   %xmm9, %xmm4
        addsd   %xmm4, %xmm3            # US4
        subsd   32(%r10), %xmm3
        mulsd   %xmm12, %xmm3
        addsd   32(%r11), %xmm3
        movsd   %xmm3, 32(%r9)
        jmp     .Lnext

.LcopyFL:
        movups  80(%rsp), %xmm8
        movups  %xmm8, 0(%r9)
        movups  96(%rsp), %xmm8
        movups  %xmm8, 16(%r9)
        movsd   112(%rsp), %xmm8
        movsd   %xmm8, 32(%r9)
        jmp     .Lnext

.LcopyFR:
        movups  120(%rsp), %xmm8
        movups  %xmm8, 0(%r9)
        movups  136(%rsp), %xmm8
        movups  %xmm8, 16(%r9)
        movsd   152(%rsp), %xmm8
        movsd   %xmm8, 32(%r9)
        jmp     .Lnext

.Lzero:
        movsd   %xmm14, 0(%r9)
        movsd   %xmm14, 8(%r9)
        movsd   %xmm14, 16(%r9)
        movsd   %xmm14, 24(%r9)
        movsd   %xmm14, 32(%r9)

.Lnext:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $40, %r9
        addq    $8, %rcx
        incq    %rax
        cmpq    %rdi, %rax
        jle     .Lloop

        addq    $216, %rsp
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
