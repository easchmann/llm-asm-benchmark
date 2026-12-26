# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny,
#                    double *flux)
#
# Arguments (System V): rdi = n, rsi = qm, rdx = qp, rcx = shock,
#                       r8 = hybrid, xmm0 = tiny, r9 = flux
#
# Loop pointers:
#   rdx = L  (qp + 7*f doubles)
#   rsi = R  (qm + 7*(f+1) doubles)
#   rcx = &shock[f]
#   r9  = F  (flux + 5*f doubles)
#   r10 = f
#
# Stack scratch: UL at 0, UR at 40, FL at 80, FR at 120 (offsets from rsp)
#
# Long-lived xmm registers:
#   xmm15 = tiny, xmm14 = 0.0
#   xmm1 = rL, xmm2 = uL, xmm3 = pL
#   xmm4 = rR, xmm5 = uR, xmm6 = pR
#   xmm9 = SL, xmm10 = SR

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann, @function

# Builds U and F for one side. Temporaries: xmm7, xmm8, xmm11, xmm12, xmm13.
.macro STATES base, uoff, foff
        movsd   (\base), %xmm7              # r
        movsd   8(\base), %xmm8             # vx
        movsd   %xmm7, \uoff(%rsp)          # U0 = r
        movapd  %xmm7, %xmm11
        mulsd   %xmm8, %xmm11
        movsd   %xmm11, \uoff+8(%rsp)       # U1 = r*vx
        movsd   16(\base), %xmm11
        mulsd   %xmm7, %xmm11
        movsd   %xmm11, \uoff+16(%rsp)      # U2 = r*vy
        movsd   24(\base), %xmm11
        mulsd   %xmm7, %xmm11
        movsd   %xmm11, \uoff+24(%rsp)      # U3 = r*vz
        # u2 = vx*vx + vy*vy + vz*vz
        movapd  %xmm8, %xmm11
        mulsd   %xmm8, %xmm11
        movsd   16(\base), %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm11
        movsd   24(\base), %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm11
        # U4 = 0.5*r*u2 + rhoe
        movsd   .Lhalf(%rip), %xmm12
        mulsd   %xmm7, %xmm12
        mulsd   %xmm11, %xmm12
        addsd   48(\base), %xmm12
        movsd   %xmm12, \uoff+32(%rsp)
        # F0 = r*u
        movapd  %xmm7, %xmm11
        mulsd   %xmm8, %xmm11
        movsd   %xmm11, \foff(%rsp)
        # F1 = F0*u + p
        movapd  %xmm11, %xmm13
        mulsd   %xmm8, %xmm13
        addsd   32(\base), %xmm13
        movsd   %xmm13, \foff+8(%rsp)
        # F2 = F0*vy
        movsd   16(\base), %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, \foff+16(%rsp)
        # F3 = F0*vz
        movsd   24(\base), %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, \foff+24(%rsp)
        # F4 = (U4 + p)*u
        addsd   32(\base), %xmm12
        mulsd   %xmm8, %xmm12
        movsd   %xmm12, \foff+32(%rsp)
.endm

# Jumps to .Lzero when tiny > x and x > 0.
.macro TINYCHK reg, lbl
        ucomisd \reg, %xmm15                # tiny > x ?
        jbe     \lbl
        ucomisd %xmm14, \reg                # x > 0 ?
        ja      .Lzero
\lbl:
.endm

spark_riemann:
        subq    $168, %rsp
        movapd  %xmm0, %xmm15
        xorpd   %xmm14, %xmm14
        addq    $56, %rsi                   # R = qm + 7
        xorl    %r10d, %r10d

.Lloop:
        movsd   (%rdx), %xmm1               # rL
        movsd   8(%rdx), %xmm2              # uL
        movsd   32(%rdx), %xmm3             # pL
        movsd   (%rsi), %xmm4               # rR
        movsd   8(%rsi), %xmm5              # uR
        movsd   32(%rsi), %xmm6             # pR

        TINYCHK %xmm1, .Lc1
        TINYCHK %xmm4, .Lc2
        TINYCHK %xmm3, .Lc3
        TINYCHK %xmm6, .Lc4

        # cL = sqrt(gL*pL/rL), cR = sqrt(gR*pR/rR)
        movsd   40(%rdx), %xmm7
        mulsd   %xmm3, %xmm7
        divsd   %xmm1, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   40(%rsi), %xmm8
        mulsd   %xmm6, %xmm8
        divsd   %xmm4, %xmm8
        sqrtsd  %xmm8, %xmm8

        # SL = min(uL-cL, uR-cR)
        movapd  %xmm2, %xmm9
        subsd   %xmm7, %xmm9
        movapd  %xmm5, %xmm11
        subsd   %xmm8, %xmm11
        minsd   %xmm11, %xmm9
        # SR = max(uL+cL, uR+cR)
        movapd  %xmm2, %xmm10
        addsd   %xmm7, %xmm10
        movapd  %xmm5, %xmm12
        addsd   %xmm8, %xmm12
        maxsd   %xmm12, %xmm10

        STATES  %rdx, 0, 80
        STATES  %rsi, 40, 120

        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx)
        jne     .Lhll
        cmpq    $0, 8(%rcx)
        je      .Lhllc

.Lhll:
        ucomisd %xmm14, %xmm9               # SL > 0
        ja      .LcopyFL
        ucomisd %xmm10, %xmm14              # 0 > SR
        ja      .LcopyFR
        movapd  %xmm10, %xmm11
        subsd   %xmm9, %xmm11               # SR - SL
        movapd  %xmm10, %xmm8
        mulsd   %xmm9, %xmm8                # SR * SL
        xorl    %eax, %eax
.Lhllv:
        movsd   80(%rsp,%rax), %xmm12
        mulsd   %xmm10, %xmm12              # SR*FL
        movsd   120(%rsp,%rax), %xmm13
        mulsd   %xmm9, %xmm13               # SL*FR
        subsd   %xmm13, %xmm12
        movsd   40(%rsp,%rax), %xmm13
        subsd   (%rsp,%rax), %xmm13         # UR - UL
        mulsd   %xmm8, %xmm13
        addsd   %xmm13, %xmm12
        divsd   %xmm11, %xmm12
        movsd   %xmm12, (%r9,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhllv
        jmp     .Lnext

.Lhllc:
        ucomisd %xmm14, %xmm9               # SL >= 0
        jae     .LcopyFL
        movapd  %xmm9, %xmm7
        subsd   %xmm2, %xmm7                # nL = SL - uL
        movapd  %xmm10, %xmm8
        subsd   %xmm5, %xmm8                # nR = SR - uR
        # numerator
        movapd  %xmm4, %xmm11
        mulsd   %xmm5, %xmm11
        mulsd   %xmm8, %xmm11
        movapd  %xmm1, %xmm12
        mulsd   %xmm2, %xmm12
        mulsd   %xmm7, %xmm12
        subsd   %xmm12, %xmm11
        addsd   %xmm3, %xmm11
        subsd   %xmm6, %xmm11
        # denominator
        movapd  %xmm4, %xmm12
        mulsd   %xmm8, %xmm12
        movapd  %xmm1, %xmm13
        mulsd   %xmm7, %xmm13
        subsd   %xmm13, %xmm12
        divsd   %xmm12, %xmm11              # qs
        # ps = rL*nL*(qs-uL) + pL
        movapd  %xmm1, %xmm12
        mulsd   %xmm7, %xmm12
        movapd  %xmm11, %xmm13
        subsd   %xmm2, %xmm13
        mulsd   %xmm13, %xmm12
        addsd   %xmm3, %xmm12               # ps

        ucomisd %xmm14, %xmm11              # qs >= 0
        jae     .Lleft
        ucomisd %xmm14, %xmm10              # SR >= 0
        jae     .Lright
        jmp     .LcopyFR

.Lleft:
        movapd  %xmm9, %xmm0                # S = SL
        movapd  %xmm9, %xmm13
        subsd   %xmm11, %xmm13              # dL
        leaq    0(%rsp), %r11               # U = UL
        leaq    80(%rsp), %rax              # FF = FL
        jmp     .Lstar

.Lright:
        movapd  %xmm10, %xmm0               # S = SR
        movapd  %xmm10, %xmm13
        subsd   %xmm11, %xmm13              # dR
        movapd  %xmm8, %xmm7                # n = nR
        movapd  %xmm5, %xmm2                # u = uR
        movapd  %xmm6, %xmm3                # p = pR
        leaq    40(%rsp), %r11              # U = UR
        leaq    120(%rsp), %rax             # FF = FR

.Lstar:
        # v = 0
        movsd   (%r11), %xmm4
        mulsd   %xmm7, %xmm4
        divsd   %xmm13, %xmm4               # US0
        movapd  %xmm4, %xmm6
        mulsd   %xmm11, %xmm6               # US1 = US0*qs
        movapd  %xmm4, %xmm5
        subsd   (%r11), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   (%rax), %xmm5
        movsd   %xmm5, (%r9)
        # v = 1
        subsd   8(%r11), %xmm6
        mulsd   %xmm0, %xmm6
        addsd   8(%rax), %xmm6
        movsd   %xmm6, 8(%r9)
        # v = 2
        movsd   16(%r11), %xmm4
        mulsd   %xmm7, %xmm4
        divsd   %xmm13, %xmm4
        subsd   16(%r11), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   16(%rax), %xmm4
        movsd   %xmm4, 16(%r9)
        # v = 3
        movsd   24(%r11), %xmm4
        mulsd   %xmm7, %xmm4
        divsd   %xmm13, %xmm4
        subsd   24(%r11), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   24(%rax), %xmm4
        movsd   %xmm4, 24(%r9)
        # v = 4
        movsd   32(%r11), %xmm4
        mulsd   %xmm7, %xmm4
        divsd   %xmm13, %xmm4
        movapd  %xmm12, %xmm5
        mulsd   %xmm11, %xmm5               # ps*qs
        movapd  %xmm3, %xmm8
        mulsd   %xmm2, %xmm8                # p*u
        subsd   %xmm8, %xmm5
        divsd   %xmm13, %xmm5
        addsd   %xmm5, %xmm4                # US4
        subsd   32(%r11), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   32(%rax), %xmm4
        movsd   %xmm4, 32(%r9)
        jmp     .Lnext

.LcopyFL:
        movupd  80(%rsp), %xmm11
        movupd  %xmm11, (%r9)
        movupd  96(%rsp), %xmm11
        movupd  %xmm11, 16(%r9)
        movsd   112(%rsp), %xmm11
        movsd   %xmm11, 32(%r9)
        jmp     .Lnext

.LcopyFR:
        movupd  120(%rsp), %xmm11
        movupd  %xmm11, (%r9)
        movupd  136(%rsp), %xmm11
        movupd  %xmm11, 16(%r9)
        movsd   152(%rsp), %xmm11
        movsd   %xmm11, 32(%r9)
        jmp     .Lnext

.Lzero:
        movupd  %xmm14, (%r9)
        movupd  %xmm14, 16(%r9)
        movsd   %xmm14, 32(%r9)

.Lnext:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $8, %rcx
        addq    $40, %r9
        incq    %r10
        cmpq    %rdi, %r10
        jle     .Lloop

        addq    $168, %rsp
        ret
        .size spark_riemann, .-spark_riemann

        .section .note.GNU-stack,"",@progbits
