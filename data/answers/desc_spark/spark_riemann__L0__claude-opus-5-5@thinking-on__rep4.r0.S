# spark_riemann: HLL / HLLC Riemann fluxes, scalar SSE2.
#
# Arguments (System V):
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
#   xmm0 = tiny, r9 = flux
#
# Pointers advanced each face f:
#   rdx = L = qp + 56*f
#   rsi = R = qm + 56*(f+1)
#   rcx = &shock[f]
#   r9  = F = flux + 40*f
#   rdi = faces remaining (starts at n+1)
#
# Stack scratch arrays (5 doubles each):
#   UL at 0(%rsp), UR at 40, FL at 80, FR at 120
#
# Long-lived registers:
#   xmm15 = tiny, xmm14 = 0.0

        .section .rodata
        .align 8
.Lhalf: .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann, @function
spark_riemann:
        subq    $200, %rsp
        movapd  %xmm0, %xmm15
        xorpd   %xmm14, %xmm14
        leaq    1(%rdi), %rdi
        addq    $56, %rsi

.Lloop:
        movsd   (%rdx), %xmm0           # rL
        movsd   8(%rdx), %xmm1          # uL
        movsd   32(%rdx), %xmm2         # pL
        movsd   (%rsi), %xmm3           # rR
        movsd   8(%rsi), %xmm4          # uR
        movsd   32(%rsi), %xmm5         # pR

        # Tiny checks: (x < tiny && x > 0) for rL, rR, pL, pR.
        # A NaN makes both comparisons false, as in the C code.
        ucomisd %xmm0, %xmm15
        jbe     1f
        ucomisd %xmm14, %xmm0
        ja      .Lzero
1:      ucomisd %xmm3, %xmm15
        jbe     2f
        ucomisd %xmm14, %xmm3
        ja      .Lzero
2:      ucomisd %xmm2, %xmm15
        jbe     3f
        ucomisd %xmm14, %xmm2
        ja      .Lzero
3:      ucomisd %xmm5, %xmm15
        jbe     4f
        ucomisd %xmm14, %xmm5
        ja      .Lzero
4:
        # Sound speeds
        movsd   40(%rdx), %xmm6
        mulsd   %xmm2, %xmm6
        divsd   %xmm0, %xmm6
        sqrtsd  %xmm6, %xmm6            # cL
        movsd   40(%rsi), %xmm7
        mulsd   %xmm5, %xmm7
        divsd   %xmm3, %xmm7
        sqrtsd  %xmm7, %xmm7            # cR

        # Wave speeds: minsd/maxsd match the C ternaries exactly
        movapd  %xmm1, %xmm8
        subsd   %xmm6, %xmm8            # uL - cL
        movapd  %xmm4, %xmm9
        subsd   %xmm7, %xmm9            # uR - cR
        minsd   %xmm9, %xmm8            # SL
        movapd  %xmm1, %xmm10
        addsd   %xmm6, %xmm10           # uL + cL
        movapd  %xmm4, %xmm11
        addsd   %xmm7, %xmm11           # uR + cR
        maxsd   %xmm11, %xmm10          # SR

        # Left state: UL, FL
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   16(%rdx), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   24(%rdx), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6            # u2L
        movsd   .Lhalf(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   48(%rdx), %xmm7         # UL4
        movsd   %xmm7, 32(%rsp)
        movsd   %xmm0, (%rsp)           # UL0
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6            # rL*uL
        movsd   %xmm6, 8(%rsp)          # UL1
        movsd   %xmm6, 80(%rsp)         # FL0
        movsd   16(%rdx), %xmm9
        mulsd   %xmm0, %xmm9
        movsd   %xmm9, 16(%rsp)         # UL2
        movsd   24(%rdx), %xmm9
        mulsd   %xmm0, %xmm9
        movsd   %xmm9, 24(%rsp)         # UL3
        movapd  %xmm6, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm2, %xmm9
        movsd   %xmm9, 88(%rsp)         # FL1
        movsd   16(%rdx), %xmm9
        mulsd   %xmm6, %xmm9
        movsd   %xmm9, 96(%rsp)         # FL2
        movsd   24(%rdx), %xmm9
        mulsd   %xmm6, %xmm9
        movsd   %xmm9, 104(%rsp)        # FL3
        addsd   %xmm2, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 112(%rsp)        # FL4

        # Right state: UR, FR
        movapd  %xmm4, %xmm6
        mulsd   %xmm4, %xmm6
        movsd   16(%rsi), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   24(%rsi), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6            # u2R
        movsd   .Lhalf(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   48(%rsi), %xmm7         # UR4
        movsd   %xmm7, 72(%rsp)
        movsd   %xmm3, 40(%rsp)         # UR0
        movapd  %xmm3, %xmm6
        mulsd   %xmm4, %xmm6            # rR*uR
        movsd   %xmm6, 48(%rsp)         # UR1
        movsd   %xmm6, 120(%rsp)        # FR0
        movsd   16(%rsi), %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 56(%rsp)         # UR2
        movsd   24(%rsi), %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 64(%rsp)         # UR3
        movapd  %xmm6, %xmm9
        mulsd   %xmm4, %xmm9
        addsd   %xmm5, %xmm9
        movsd   %xmm9, 128(%rsp)        # FR1
        movsd   16(%rsi), %xmm9
        mulsd   %xmm6, %xmm9
        movsd   %xmm9, 136(%rsp)        # FR2
        movsd   24(%rsi), %xmm9
        mulsd   %xmm6, %xmm9
        movsd   %xmm9, 144(%rsp)        # FR3
        addsd   %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        movsd   %xmm7, 152(%rsp)        # FR4

        # Use HLL if hybrid and a neighbouring cell is flagged
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx)
        jne     .Lhll
        cmpq    $0, 8(%rcx)
        je      .Lhllc

.Lhll:
        ucomisd %xmm14, %xmm8           # SL > 0 ?
        ja      .LcopyFL
        ucomisd %xmm10, %xmm14          # 0 > SR ?
        ja      .LcopyFR
        movapd  %xmm10, %xmm11
        mulsd   %xmm8, %xmm11           # SR*SL
        movapd  %xmm10, %xmm12
        subsd   %xmm8, %xmm12           # SR-SL
        xorl    %r10d, %r10d
5:      movsd   80(%rsp,%r10), %xmm6
        mulsd   %xmm10, %xmm6           # SR*FL
        movsd   120(%rsp,%r10), %xmm7
        mulsd   %xmm8, %xmm7            # SL*FR
        subsd   %xmm7, %xmm6
        movsd   40(%rsp,%r10), %xmm7
        subsd   (%rsp,%r10), %xmm7      # UR-UL
        mulsd   %xmm11, %xmm7
        addsd   %xmm7, %xmm6
        divsd   %xmm12, %xmm6
        movsd   %xmm6, (%r9,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jne     5b
        jmp     .Lnext

.Lhllc:
        ucomisd %xmm14, %xmm8           # SL >= 0 ?
        jae     .LcopyFL
        movapd  %xmm8, %xmm9
        subsd   %xmm1, %xmm9            # nL = SL - uL
        movapd  %xmm10, %xmm11
        subsd   %xmm4, %xmm11           # nR = SR - uR
        movsd   120(%rsp), %xmm6
        mulsd   %xmm11, %xmm6           # rR*uR*nR
        movsd   80(%rsp), %xmm7
        mulsd   %xmm9, %xmm7            # rL*uL*nL
        subsd   %xmm7, %xmm6
        addsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6            # numerator
        movapd  %xmm3, %xmm7
        mulsd   %xmm11, %xmm7
        movapd  %xmm0, %xmm12
        mulsd   %xmm9, %xmm12
        subsd   %xmm12, %xmm7           # denominator
        divsd   %xmm7, %xmm6            # qs
        movapd  %xmm8, %xmm7
        subsd   %xmm6, %xmm7            # dL
        movapd  %xmm10, %xmm12
        subsd   %xmm6, %xmm12           # dR
        mulsd   %xmm9, %xmm0            # rL*nL
        movapd  %xmm6, %xmm13
        subsd   %xmm1, %xmm13           # qs - uL
        mulsd   %xmm13, %xmm0
        addsd   %xmm2, %xmm0            # ps

        ucomisd %xmm14, %xmm6           # qs >= 0 ?
        jae     .Lleft
        ucomisd %xmm14, %xmm10          # SR >= 0 ?
        jb      .LcopyFR                # also taken for NaN
        # Right star state: map right values onto the left registers
        movapd  %xmm10, %xmm8           # S = SR
        movapd  %xmm11, %xmm9           # N = nR
        movapd  %xmm12, %xmm7           # D = dR
        movapd  %xmm5, %xmm2            # P = pR
        movapd  %xmm4, %xmm1            # u = uR
        leaq    40(%rsp), %r10          # U  = UR
        leaq    120(%rsp), %r11         # FF = FR
        jmp     .Lstar
.Lleft:
        leaq    (%rsp), %r10            # U  = UL
        leaq    80(%rsp), %r11          # FF = FL
.Lstar:
        # S=xmm8 N=xmm9 D=xmm7 P=xmm2 u=xmm1 qs=xmm6 ps=xmm0
        movsd   (%r10), %xmm11
        mulsd   %xmm9, %xmm11
        divsd   %xmm7, %xmm11           # US0
        movapd  %xmm11, %xmm13
        subsd   (%r10), %xmm13
        mulsd   %xmm8, %xmm13
        addsd   (%r11), %xmm13
        movsd   %xmm13, (%r9)

        movapd  %xmm11, %xmm13
        mulsd   %xmm6, %xmm13           # US1
        subsd   8(%r10), %xmm13
        mulsd   %xmm8, %xmm13
        addsd   8(%r11), %xmm13
        movsd   %xmm13, 8(%r9)

        movsd   16(%r10), %xmm13
        mulsd   %xmm9, %xmm13
        divsd   %xmm7, %xmm13           # US2
        subsd   16(%r10), %xmm13
        mulsd   %xmm8, %xmm13
        addsd   16(%r11), %xmm13
        movsd   %xmm13, 16(%r9)

        movsd   24(%r10), %xmm13
        mulsd   %xmm9, %xmm13
        divsd   %xmm7, %xmm13           # US3
        subsd   24(%r10), %xmm13
        mulsd   %xmm8, %xmm13
        addsd   24(%r11), %xmm13
        movsd   %xmm13, 24(%r9)

        movsd   32(%r10), %xmm13
        mulsd   %xmm9, %xmm13
        divsd   %xmm7, %xmm13
        movapd  %xmm0, %xmm12
        mulsd   %xmm6, %xmm12           # ps*qs
        movapd  %xmm2, %xmm3
        mulsd   %xmm1, %xmm3            # P*u
        subsd   %xmm3, %xmm12
        divsd   %xmm7, %xmm12
        addsd   %xmm12, %xmm13          # US4
        subsd   32(%r10), %xmm13
        mulsd   %xmm8, %xmm13
        addsd   32(%r11), %xmm13
        movsd   %xmm13, 32(%r9)
        jmp     .Lnext

.LcopyFL:
        movupd  80(%rsp), %xmm6
        movupd  96(%rsp), %xmm7
        movsd   112(%rsp), %xmm9
        movupd  %xmm6, (%r9)
        movupd  %xmm7, 16(%r9)
        movsd   %xmm9, 32(%r9)
        jmp     .Lnext

.LcopyFR:
        movupd  120(%rsp), %xmm6
        movupd  136(%rsp), %xmm7
        movsd   152(%rsp), %xmm9
        movupd  %xmm6, (%r9)
        movupd  %xmm7, 16(%r9)
        movsd   %xmm9, 32(%r9)
        jmp     .Lnext

.Lzero:
        xorpd   %xmm6, %xmm6
        movupd  %xmm6, (%r9)
        movupd  %xmm6, 16(%r9)
        movsd   %xmm6, 32(%r9)

.Lnext:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $40, %r9
        addq    $8, %rcx
        decq    %rdi
        jnz     .Lloop

        addq    $200, %rsp
        ret
        .size spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
