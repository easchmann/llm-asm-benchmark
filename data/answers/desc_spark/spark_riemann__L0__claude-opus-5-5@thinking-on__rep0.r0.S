# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

        .section .rodata
        .align 8
.Lhalf: .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann, @function
spark_riemann:
        subq    $160, %rsp              # UL:0 UR:40 FL:80 FR:120
        movapd  %xmm0, %xmm15           # tiny
        xorpd   %xmm14, %xmm14          # 0.0
        leaq    1(%rdi), %r11           # iterations = n+1
        addq    $56, %rsi               # R pointer = qm + 7*(f+1)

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
        # sound speeds
        movsd   40(%rdx), %xmm8
        mulsd   %xmm2, %xmm8
        divsd   %xmm0, %xmm8
        sqrtsd  %xmm8, %xmm8            # cL
        movsd   40(%rsi), %xmm9
        mulsd   %xmm5, %xmm9
        divsd   %xmm3, %xmm9
        sqrtsd  %xmm9, %xmm9            # cR

        movapd  %xmm1, %xmm6
        subsd   %xmm8, %xmm6            # uL-cL
        movapd  %xmm4, %xmm10
        subsd   %xmm9, %xmm10           # uR-cR
        minsd   %xmm10, %xmm6           # SL
        movapd  %xmm1, %xmm7
        addsd   %xmm8, %xmm7            # uL+cL
        movapd  %xmm4, %xmm10
        addsd   %xmm9, %xmm10           # uR+cR
        maxsd   %xmm10, %xmm7           # SR

        # ---- left state ----
        movsd   16(%rdx), %xmm8         # vyL
        movsd   24(%rdx), %xmm9         # vzL
        movapd  %xmm1, %xmm10
        mulsd   %xmm1, %xmm10
        movapd  %xmm8, %xmm11
        mulsd   %xmm8, %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm9, %xmm11
        mulsd   %xmm9, %xmm11
        addsd   %xmm11, %xmm10          # u2L
        movsd   %xmm0, 0(%rsp)          # UL0
        movapd  %xmm0, %xmm11
        mulsd   %xmm1, %xmm11           # rL*uL
        movsd   %xmm11, 8(%rsp)         # UL1
        movsd   %xmm11, 80(%rsp)        # FL0
        movapd  %xmm0, %xmm13
        mulsd   %xmm8, %xmm13
        movsd   %xmm13, 16(%rsp)        # UL2
        movapd  %xmm0, %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm13, 24(%rsp)        # UL3
        movsd   .Lhalf(%rip), %xmm12
        mulsd   %xmm0, %xmm12
        mulsd   %xmm10, %xmm12
        addsd   48(%rdx), %xmm12        # UL4
        movsd   %xmm12, 32(%rsp)
        movapd  %xmm11, %xmm13
        mulsd   %xmm1, %xmm13
        addsd   %xmm2, %xmm13
        movsd   %xmm13, 88(%rsp)        # FL1
        movapd  %xmm11, %xmm13
        mulsd   %xmm8, %xmm13
        movsd   %xmm13, 96(%rsp)        # FL2
        movapd  %xmm11, %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm13, 104(%rsp)       # FL3
        addsd   %xmm2, %xmm12
        mulsd   %xmm1, %xmm12
        movsd   %xmm12, 112(%rsp)       # FL4

        # ---- right state ----
        movsd   16(%rsi), %xmm8         # vyR
        movsd   24(%rsi), %xmm9         # vzR
        movapd  %xmm4, %xmm10
        mulsd   %xmm4, %xmm10
        movapd  %xmm8, %xmm11
        mulsd   %xmm8, %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm9, %xmm11
        mulsd   %xmm9, %xmm11
        addsd   %xmm11, %xmm10          # u2R
        movsd   %xmm3, 40(%rsp)         # UR0
        movapd  %xmm3, %xmm11
        mulsd   %xmm4, %xmm11           # rR*uR
        movsd   %xmm11, 48(%rsp)        # UR1
        movsd   %xmm11, 120(%rsp)       # FR0
        movapd  %xmm3, %xmm13
        mulsd   %xmm8, %xmm13
        movsd   %xmm13, 56(%rsp)        # UR2
        movapd  %xmm3, %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm13, 64(%rsp)        # UR3
        movsd   .Lhalf(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        mulsd   %xmm10, %xmm12
        addsd   48(%rsi), %xmm12        # UR4
        movsd   %xmm12, 72(%rsp)
        movapd  %xmm11, %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm5, %xmm13
        movsd   %xmm13, 128(%rsp)       # FR1
        movapd  %xmm11, %xmm13
        mulsd   %xmm8, %xmm13
        movsd   %xmm13, 136(%rsp)       # FR2
        movapd  %xmm11, %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm13, 144(%rsp)       # FR3
        addsd   %xmm5, %xmm12
        mulsd   %xmm4, %xmm12
        movsd   %xmm12, 152(%rsp)       # FR4

        # ---- hybrid HLL ----
        testq   %r8, %r8
        jz      .Lhllc
        movq    (%rcx), %rax
        orq     8(%rcx), %rax
        jz      .Lhllc

        ucomisd %xmm14, %xmm6           # SL > 0
        ja      .LcopyFL
        ucomisd %xmm7, %xmm14           # 0 > SR
        ja      .LcopyFR
        movapd  %xmm7, %xmm8
        subsd   %xmm6, %xmm8            # SR-SL
        movapd  %xmm7, %xmm9
        mulsd   %xmm6, %xmm9            # SR*SL
        xorl    %eax, %eax
.Lhll_loop:
        movsd   80(%rsp,%rax), %xmm10
        mulsd   %xmm7, %xmm10           # SR*FL
        movsd   120(%rsp,%rax), %xmm11
        mulsd   %xmm6, %xmm11           # SL*FR
        subsd   %xmm11, %xmm10
        movsd   40(%rsp,%rax), %xmm11
        subsd   (%rsp,%rax), %xmm11     # UR-UL
        mulsd   %xmm9, %xmm11
        addsd   %xmm11, %xmm10
        divsd   %xmm8, %xmm10
        movsd   %xmm10, (%r9,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhll_loop
        jmp     .Lnext

        # ---- HLLC ----
.Lhllc:
        ucomisd %xmm14, %xmm6           # SL >= 0
        jae     .LcopyFL
        movapd  %xmm7, %xmm10
        subsd   %xmm4, %xmm10           # nR = SR-uR
        movapd  %xmm6, %xmm11
        subsd   %xmm1, %xmm11           # nL = SL-uL
        movapd  %xmm3, %xmm8
        mulsd   %xmm4, %xmm8
        mulsd   %xmm10, %xmm8           # rR*uR*(SR-uR)
        movapd  %xmm0, %xmm9
        mulsd   %xmm1, %xmm9
        mulsd   %xmm11, %xmm9           # rL*uL*(SL-uL)
        subsd   %xmm9, %xmm8
        addsd   %xmm2, %xmm8
        subsd   %xmm5, %xmm8            # numerator
        movapd  %xmm3, %xmm9
        mulsd   %xmm10, %xmm9
        movapd  %xmm0, %xmm12
        mulsd   %xmm11, %xmm12
        subsd   %xmm12, %xmm9           # denominator
        divsd   %xmm9, %xmm8            # qs
        movapd  %xmm0, %xmm12
        mulsd   %xmm11, %xmm12          # rL*nL
        movapd  %xmm8, %xmm13
        subsd   %xmm1, %xmm13           # qs-uL
        mulsd   %xmm13, %xmm12
        addsd   %xmm2, %xmm12           # ps

        ucomisd %xmm14, %xmm8           # qs >= 0
        jae     .Lleft
        ucomisd %xmm14, %xmm7           # SR >= 0
        jae     .Lright
        jmp     .LcopyFR

.Lleft:
        movapd  %xmm11, %xmm13          # n = nL
        movapd  %xmm6, %xmm10
        subsd   %xmm8, %xmm10           # d = SL-qs
        movapd  %xmm6, %xmm9            # S = SL
        movapd  %xmm2, %xmm11
        mulsd   %xmm1, %xmm11           # pL*uL
        leaq    0(%rsp), %rax
        leaq    80(%rsp), %r10
        jmp     .Lstar
.Lright:
        movapd  %xmm10, %xmm13          # n = nR
        movapd  %xmm7, %xmm10
        subsd   %xmm8, %xmm10           # d = SR-qs
        movapd  %xmm7, %xmm9            # S = SR
        movapd  %xmm5, %xmm11
        mulsd   %xmm4, %xmm11           # pR*uR
        leaq    40(%rsp), %rax
        leaq    120(%rsp), %r10
.Lstar:
        movsd   (%rax), %xmm0
        mulsd   %xmm13, %xmm0
        divsd   %xmm10, %xmm0           # US0
        movapd  %xmm0, %xmm1
        mulsd   %xmm8, %xmm1            # US1
        movsd   16(%rax), %xmm2
        mulsd   %xmm13, %xmm2
        divsd   %xmm10, %xmm2           # US2
        movsd   24(%rax), %xmm3
        mulsd   %xmm13, %xmm3
        divsd   %xmm10, %xmm3           # US3
        movsd   32(%rax), %xmm4
        mulsd   %xmm13, %xmm4
        divsd   %xmm10, %xmm4
        movapd  %xmm12, %xmm5
        mulsd   %xmm8, %xmm5
        subsd   %xmm11, %xmm5
        divsd   %xmm10, %xmm5
        addsd   %xmm5, %xmm4            # US4

        subsd   (%rax), %xmm0
        mulsd   %xmm9, %xmm0
        addsd   (%r10), %xmm0
        movsd   %xmm0, 0(%r9)
        subsd   8(%rax), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   8(%r10), %xmm1
        movsd   %xmm1, 8(%r9)
        subsd   16(%rax), %xmm2
        mulsd   %xmm9, %xmm2
        addsd   16(%r10), %xmm2
        movsd   %xmm2, 16(%r9)
        subsd   24(%rax), %xmm3
        mulsd   %xmm9, %xmm3
        addsd   24(%r10), %xmm3
        movsd   %xmm3, 24(%r9)
        subsd   32(%rax), %xmm4
        mulsd   %xmm9, %xmm4
        addsd   32(%r10), %xmm4
        movsd   %xmm4, 32(%r9)
        jmp     .Lnext

.LcopyFL:
        movupd  80(%rsp), %xmm0
        movupd  96(%rsp), %xmm1
        movsd   112(%rsp), %xmm2
        movupd  %xmm0, 0(%r9)
        movupd  %xmm1, 16(%r9)
        movsd   %xmm2, 32(%r9)
        jmp     .Lnext

.LcopyFR:
        movupd  120(%rsp), %xmm0
        movupd  136(%rsp), %xmm1
        movsd   152(%rsp), %xmm2
        movupd  %xmm0, 0(%r9)
        movupd  %xmm1, 16(%r9)
        movsd   %xmm2, 32(%r9)
        jmp     .Lnext

.Lzero:
        movupd  %xmm14, 0(%r9)
        movupd  %xmm14, 16(%r9)
        movsd   %xmm14, 32(%r9)

.Lnext:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $8, %rcx
        addq    $40, %r9
        decq    %r11
        jnz     .Lloop

        addq    $160, %rsp
        ret
        .size spark_riemann, .-spark_riemann

        .section .note.GNU-stack,"",@progbits
