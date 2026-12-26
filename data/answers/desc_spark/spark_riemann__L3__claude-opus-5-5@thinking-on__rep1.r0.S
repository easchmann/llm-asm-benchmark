# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# Arguments (System V):
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
#
# Register use inside the loop:
#   rax = face index f        r10 = qp + 56*f      (left state, cell f-1)
#   r11 = qm + 56*(f+1)       (right state, cell f)
#   r9  = flux + 40*f         xmm14 = 0.0          xmm15 = tiny
#   xmm8 = SL                 xmm9  = SR
#
# Stack frame:
#   0(%rsp)   UL[5]    40(%rsp)  FL[5]
#   80(%rsp)  UR[5]    120(%rsp) FR[5]

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        subq    $168, %rsp
        movapd  %xmm0, %xmm15            # tiny
        xorpd   %xmm14, %xmm14           # 0.0
        movq    %rdx, %r10               # qp, left state of face 0
        leaq    56(%rsi), %r11           # qm, right state of face 0
        xorl    %eax, %eax               # f = 0

.Lloop:
        # ---- tiny check: x > 0 && x < tiny gives a zero flux ----
        movsd   0(%r10), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     1f
        ucomisd %xmm0, %xmm15
        ja      .Lzero
1:
        movsd   32(%r10), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     2f
        ucomisd %xmm0, %xmm15
        ja      .Lzero
2:
        movsd   0(%r11), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     3f
        ucomisd %xmm0, %xmm15
        ja      .Lzero
3:
        movsd   32(%r11), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     4f
        ucomisd %xmm0, %xmm15
        ja      .Lzero
4:
        # ---- left state ----
        movsd   0(%r10), %xmm0           # rho
        movsd   8(%r10), %xmm1           # u
        movsd   16(%r10), %xmm2          # v
        movsd   24(%r10), %xmm3          # w
        movsd   32(%r10), %xmm4          # p
        movsd   40(%r10), %xmm5          # gamma
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5             # c
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .Lhalf(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm7, %xmm6
        addsd   48(%r10), %xmm6          # E
        movsd   %xmm0, 0(%rsp)
        movapd  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7             # rho*u
        movsd   %xmm7, 8(%rsp)
        movsd   %xmm7, 40(%rsp)
        movapd  %xmm0, %xmm12
        mulsd   %xmm2, %xmm12
        movsd   %xmm12, 16(%rsp)
        movapd  %xmm0, %xmm12
        mulsd   %xmm3, %xmm12
        movsd   %xmm12, 24(%rsp)
        movsd   %xmm6, 32(%rsp)
        movapd  %xmm7, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm4, %xmm12
        movsd   %xmm12, 48(%rsp)
        movapd  %xmm7, %xmm12
        mulsd   %xmm2, %xmm12
        movsd   %xmm12, 56(%rsp)
        movapd  %xmm7, %xmm12
        mulsd   %xmm3, %xmm12
        movsd   %xmm12, 64(%rsp)
        movapd  %xmm6, %xmm12
        addsd   %xmm4, %xmm12
        mulsd   %xmm1, %xmm12
        movsd   %xmm12, 72(%rsp)
        movapd  %xmm1, %xmm8
        subsd   %xmm5, %xmm8             # uL - cL
        movapd  %xmm1, %xmm9
        addsd   %xmm5, %xmm9             # uL + cL

        # ---- right state ----
        movsd   0(%r11), %xmm0
        movsd   8(%r11), %xmm1
        movsd   16(%r11), %xmm2
        movsd   24(%r11), %xmm3
        movsd   32(%r11), %xmm4
        movsd   40(%r11), %xmm5
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .Lhalf(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm7, %xmm6
        addsd   48(%r11), %xmm6
        movsd   %xmm0, 80(%rsp)
        movapd  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 88(%rsp)
        movsd   %xmm7, 120(%rsp)
        movapd  %xmm0, %xmm12
        mulsd   %xmm2, %xmm12
        movsd   %xmm12, 96(%rsp)
        movapd  %xmm0, %xmm12
        mulsd   %xmm3, %xmm12
        movsd   %xmm12, 104(%rsp)
        movsd   %xmm6, 112(%rsp)
        movapd  %xmm7, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm4, %xmm12
        movsd   %xmm12, 128(%rsp)
        movapd  %xmm7, %xmm12
        mulsd   %xmm2, %xmm12
        movsd   %xmm12, 136(%rsp)
        movapd  %xmm7, %xmm12
        mulsd   %xmm3, %xmm12
        movsd   %xmm12, 144(%rsp)
        movapd  %xmm6, %xmm12
        addsd   %xmm4, %xmm12
        mulsd   %xmm1, %xmm12
        movsd   %xmm12, 152(%rsp)
        movapd  %xmm1, %xmm10
        subsd   %xmm5, %xmm10
        movapd  %xmm1, %xmm11
        addsd   %xmm5, %xmm11
        minsd   %xmm10, %xmm8            # SL
        maxsd   %xmm11, %xmm9            # SR

        # ---- solver selection ----
        testq   %r8, %r8
        je      .Lhllc
        movq    (%rcx,%rax,8), %rdx
        orq     8(%rcx,%rax,8), %rdx
        je      .Lhllc

        # ---- HLLE ----
        ucomisd %xmm14, %xmm8
        ja      .LcopyFL                 # SL > 0
        ucomisd %xmm9, %xmm14
        ja      .LcopyFR                 # SR < 0
        movapd  %xmm9, %xmm10
        subsd   %xmm8, %xmm10            # SR - SL
        movapd  %xmm9, %xmm11
        mulsd   %xmm8, %xmm11            # SR * SL
        xorl    %edx, %edx
.Lhlle_k:
        movsd   40(%rsp,%rdx), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   120(%rsp,%rdx), %xmm1
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        movsd   80(%rsp,%rdx), %xmm1
        subsd   0(%rsp,%rdx), %xmm1
        mulsd   %xmm11, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, (%r9,%rdx)
        addq    $8, %rdx
        cmpq    $40, %rdx
        jne     .Lhlle_k
        jmp     .Lnext

        # ---- HLLC ----
.Lhllc:
        ucomisd %xmm14, %xmm8
        jae     .LcopyFL                 # SL >= 0
        movsd   0(%r10), %xmm0           # rhoL
        movsd   8(%r10), %xmm1           # uL
        movsd   32(%r10), %xmm4          # pL
        movsd   0(%r11), %xmm2           # rhoR
        movsd   8(%r11), %xmm3           # uR
        movsd   32(%r11), %xmm5          # pR
        movapd  %xmm9, %xmm6
        subsd   %xmm3, %xmm6             # SR - uR
        movapd  %xmm8, %xmm7
        subsd   %xmm1, %xmm7             # SL - uL
        movsd   88(%rsp), %xmm10         # rhoR*uR
        mulsd   %xmm6, %xmm10
        movsd   8(%rsp), %xmm11          # rhoL*uL
        mulsd   %xmm7, %xmm11
        subsd   %xmm11, %xmm10
        addsd   %xmm4, %xmm10
        subsd   %xmm5, %xmm10            # numerator
        movapd  %xmm2, %xmm11
        mulsd   %xmm6, %xmm11
        movapd  %xmm0, %xmm12
        mulsd   %xmm7, %xmm12            # rhoL*(SL-uL)
        subsd   %xmm12, %xmm11
        divsd   %xmm11, %xmm10           # qs
        movapd  %xmm10, %xmm13
        subsd   %xmm1, %xmm13
        mulsd   %xmm13, %xmm12
        addsd   %xmm4, %xmm12            # ps

        ucomisd %xmm14, %xmm10
        jae     .Lstar_left
        ucomisd %xmm14, %xmm9
        jae     .Lstar_right
        jmp     .LcopyFR

.Lstar_left:
        movapd  %xmm8, %xmm13            # S = SL
        movq    %r10, %rsi
        movq    %rsp, %rdx
        jmp     .Lstar
.Lstar_right:
        movapd  %xmm9, %xmm13            # S = SR
        movq    %r11, %rsi
        leaq    80(%rsp), %rdx
.Lstar:
        movsd   8(%rsi), %xmm1           # u
        movsd   32(%rsi), %xmm4          # p
        movapd  %xmm13, %xmm2
        subsd   %xmm10, %xmm2            # S - qs
        movapd  %xmm13, %xmm3
        subsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3             # r

        # component 0
        movsd   0(%rdx), %xmm5
        mulsd   %xmm3, %xmm5             # rho*r
        movapd  %xmm5, %xmm6
        subsd   0(%rdx), %xmm6
        mulsd   %xmm13, %xmm6
        addsd   40(%rdx), %xmm6
        movsd   %xmm6, 0(%r9)
        # component 1
        movapd  %xmm5, %xmm6
        mulsd   %xmm10, %xmm6            # rho*r*qs
        subsd   8(%rdx), %xmm6
        mulsd   %xmm13, %xmm6
        addsd   48(%rdx), %xmm6
        movsd   %xmm6, 8(%r9)
        # component 2
        movsd   16(%rdx), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   16(%rdx), %xmm6
        mulsd   %xmm13, %xmm6
        addsd   56(%rdx), %xmm6
        movsd   %xmm6, 16(%r9)
        # component 3
        movsd   24(%rdx), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   24(%rdx), %xmm6
        mulsd   %xmm13, %xmm6
        addsd   64(%rdx), %xmm6
        movsd   %xmm6, 24(%r9)
        # component 4
        movapd  %xmm12, %xmm7
        mulsd   %xmm10, %xmm7            # ps*qs
        movapd  %xmm4, %xmm0
        mulsd   %xmm1, %xmm0             # p*u
        subsd   %xmm0, %xmm7
        divsd   %xmm2, %xmm7
        movsd   32(%rdx), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm7, %xmm6
        subsd   32(%rdx), %xmm6
        mulsd   %xmm13, %xmm6
        addsd   72(%rdx), %xmm6
        movsd   %xmm6, 32(%r9)
        jmp     .Lnext

.LcopyFL:
        movupd  40(%rsp), %xmm0
        movupd  56(%rsp), %xmm1
        movsd   72(%rsp), %xmm2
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
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, 0(%r9)
        movupd  %xmm0, 16(%r9)
        movsd   %xmm0, 32(%r9)

.Lnext:
        addq    $56, %r10
        addq    $56, %r11
        addq    $40, %r9
        incq    %rax
        cmpq    %rdi, %rax
        jle     .Lloop

        addq    $168, %rsp
        ret
        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
