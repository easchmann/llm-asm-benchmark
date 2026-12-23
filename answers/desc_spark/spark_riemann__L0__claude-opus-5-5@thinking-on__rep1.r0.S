        .section .rodata
        .align 8
.Lhalf: .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann, @function

# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
# stack: UL 0, UR 40, FL 80, FR 120, tiny 200

        .macro TCHK x
        ucomisd \x, %xmm0          # tiny > x ?
        jbe     1f
        ucomisd %xmm15, \x         # x > 0 ?
        ja      .Lzero
1:
        .endm

        .macro STATE base, Uo, Fo
        movsd   (\base), %xmm11            # r
        movsd   %xmm11, \Uo(%rsp)
        movsd   8(\base), %xmm12           # vx
        movapd  %xmm12, %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, \Uo+8(%rsp)
        movsd   16(\base), %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, \Uo+16(%rsp)
        movsd   24(\base), %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, \Uo+24(%rsp)
        movapd  %xmm12, %xmm13
        mulsd   %xmm12, %xmm13             # vx*vx
        movsd   16(\base), %xmm14
        mulsd   %xmm14, %xmm14
        addsd   %xmm14, %xmm13
        movsd   24(\base), %xmm14
        mulsd   %xmm14, %xmm14
        addsd   %xmm14, %xmm13             # u2
        movsd   .Lhalf(%rip), %xmm14
        mulsd   %xmm11, %xmm14
        mulsd   %xmm13, %xmm14
        addsd   48(\base), %xmm14          # U4
        movsd   %xmm14, \Uo+32(%rsp)
        movapd  %xmm11, %xmm13
        mulsd   %xmm12, %xmm13             # F0 = r*u
        movsd   %xmm13, \Fo(%rsp)
        movapd  %xmm13, %xmm11
        mulsd   %xmm12, %xmm11
        addsd   32(\base), %xmm11
        movsd   %xmm11, \Fo+8(%rsp)
        movsd   16(\base), %xmm11
        mulsd   %xmm13, %xmm11
        movsd   %xmm11, \Fo+16(%rsp)
        movsd   24(\base), %xmm11
        mulsd   %xmm13, %xmm11
        movsd   %xmm11, \Fo+24(%rsp)
        addsd   32(\base), %xmm14
        mulsd   %xmm12, %xmm14
        movsd   %xmm14, \Fo+32(%rsp)
        .endm

# S, n, d, p, u registers; qs in xmm11, ps in xmm14
        .macro STAR Uo, Fo, S, nn, dd, pp, uu
        movsd   \Uo(%rsp), %xmm0
        mulsd   \nn, %xmm0
        divsd   \dd, %xmm0                 # US0
        movapd  %xmm0, %xmm1
        subsd   \Uo(%rsp), %xmm0
        mulsd   \S, %xmm0
        addsd   \Fo(%rsp), %xmm0
        movsd   %xmm0, (%r9)
        movapd  %xmm1, %xmm0
        mulsd   %xmm11, %xmm0              # US1
        subsd   \Uo+8(%rsp), %xmm0
        mulsd   \S, %xmm0
        addsd   \Fo+8(%rsp), %xmm0
        movsd   %xmm0, 8(%r9)
        movsd   \Uo+16(%rsp), %xmm0
        mulsd   \nn, %xmm0
        divsd   \dd, %xmm0
        subsd   \Uo+16(%rsp), %xmm0
        mulsd   \S, %xmm0
        addsd   \Fo+16(%rsp), %xmm0
        movsd   %xmm0, 16(%r9)
        movsd   \Uo+24(%rsp), %xmm0
        mulsd   \nn, %xmm0
        divsd   \dd, %xmm0
        subsd   \Uo+24(%rsp), %xmm0
        mulsd   \S, %xmm0
        addsd   \Fo+24(%rsp), %xmm0
        movsd   %xmm0, 24(%r9)
        movsd   \Uo+32(%rsp), %xmm0
        mulsd   \nn, %xmm0
        divsd   \dd, %xmm0
        movapd  %xmm14, %xmm1
        mulsd   %xmm11, %xmm1              # ps*qs
        movapd  \pp, %xmm4
        mulsd   \uu, %xmm4                 # p*u
        subsd   %xmm4, %xmm1
        divsd   \dd, %xmm1
        addsd   %xmm1, %xmm0               # US4
        subsd   \Uo+32(%rsp), %xmm0
        mulsd   \S, %xmm0
        addsd   \Fo+32(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        .endm

spark_riemann:
        subq    $216, %rsp
        movsd   %xmm0, 200(%rsp)
        leaq    1(%rdi), %rdi
        movq    %rdx, %r10                 # L
        leaq    56(%rsi), %r11             # R
.Lloop:
        movsd   200(%rsp), %xmm0
        xorpd   %xmm15, %xmm15
        movsd   (%r10), %xmm1              # rL
        movsd   8(%r10), %xmm2             # uL
        movsd   32(%r10), %xmm3            # pL
        movsd   (%r11), %xmm4              # rR
        movsd   8(%r11), %xmm5             # uR
        movsd   32(%r11), %xmm6            # pR

        TCHK    %xmm1
        TCHK    %xmm4
        TCHK    %xmm3
        TCHK    %xmm6

        movsd   40(%r10), %xmm7
        mulsd   %xmm3, %xmm7
        divsd   %xmm1, %xmm7
        sqrtsd  %xmm7, %xmm7               # cL
        movsd   40(%r11), %xmm8
        mulsd   %xmm6, %xmm8
        divsd   %xmm4, %xmm8
        sqrtsd  %xmm8, %xmm8               # cR

        movapd  %xmm2, %xmm9
        subsd   %xmm7, %xmm9
        movapd  %xmm5, %xmm10
        subsd   %xmm8, %xmm10
        minsd   %xmm10, %xmm9              # SL
        movapd  %xmm2, %xmm10
        addsd   %xmm7, %xmm10
        movapd  %xmm5, %xmm11
        addsd   %xmm8, %xmm11
        maxsd   %xmm11, %xmm10             # SR

        STATE   %r10, 0, 80
        STATE   %r11, 40, 120

        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx)
        jne     .Lhll
        cmpq    $0, 8(%rcx)
        je      .Lhllc
.Lhll:
        ucomisd %xmm15, %xmm9
        ja      .LcopyL
        ucomisd %xmm10, %xmm15
        ja      .LcopyR
        movapd  %xmm10, %xmm11
        mulsd   %xmm9, %xmm11              # SR*SL
        movapd  %xmm10, %xmm12
        subsd   %xmm9, %xmm12              # SR-SL
        xorl    %eax, %eax
.Lhl:
        movsd   80(%rsp,%rax), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   120(%rsp,%rax), %xmm1
        mulsd   %xmm9, %xmm1
        subsd   %xmm1, %xmm0
        movsd   40(%rsp,%rax), %xmm1
        subsd   (%rsp,%rax), %xmm1
        mulsd   %xmm11, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, (%r9,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhl
        jmp     .Lnext

.Lhllc:
        ucomisd %xmm15, %xmm9
        jae     .LcopyL
        movapd  %xmm9, %xmm7
        subsd   %xmm2, %xmm7               # nL
        movapd  %xmm10, %xmm8
        subsd   %xmm5, %xmm8               # nR
        movapd  %xmm4, %xmm11
        mulsd   %xmm5, %xmm11
        mulsd   %xmm8, %xmm11
        movapd  %xmm1, %xmm12
        mulsd   %xmm2, %xmm12
        mulsd   %xmm7, %xmm12
        subsd   %xmm12, %xmm11
        addsd   %xmm3, %xmm11
        subsd   %xmm6, %xmm11              # numerator
        movapd  %xmm4, %xmm12
        mulsd   %xmm8, %xmm12
        movapd  %xmm1, %xmm13
        mulsd   %xmm7, %xmm13
        subsd   %xmm13, %xmm12
        divsd   %xmm12, %xmm11             # qs
        movapd  %xmm9, %xmm12
        subsd   %xmm11, %xmm12             # dL
        movapd  %xmm10, %xmm13
        subsd   %xmm11, %xmm13             # dR
        movapd  %xmm11, %xmm0
        subsd   %xmm2, %xmm0               # qs-uL
        movapd  %xmm1, %xmm14
        mulsd   %xmm7, %xmm14
        mulsd   %xmm0, %xmm14
        addsd   %xmm3, %xmm14              # ps

        ucomisd %xmm15, %xmm11
        jae     .Lleft
        ucomisd %xmm15, %xmm10
        jae     .Lright
        jmp     .LcopyR
.Lleft:
        STAR    0, 80, %xmm9, %xmm7, %xmm12, %xmm3, %xmm2
        jmp     .Lnext
.Lright:
        STAR    40, 120, %xmm10, %xmm8, %xmm13, %xmm6, %xmm5
        jmp     .Lnext

.LcopyL:
        movupd  80(%rsp), %xmm0
        movupd  %xmm0, (%r9)
        movupd  96(%rsp), %xmm0
        movupd  %xmm0, 16(%r9)
        movsd   112(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lnext
.LcopyR:
        movupd  120(%rsp), %xmm0
        movupd  %xmm0, (%r9)
        movupd  136(%rsp), %xmm0
        movupd  %xmm0, 16(%r9)
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lnext
.Lzero:
        xorpd   %xmm15, %xmm15
        movupd  %xmm15, (%r9)
        movupd  %xmm15, 16(%r9)
        movsd   %xmm15, 32(%r9)
.Lnext:
        addq    $56, %r10
        addq    $56, %r11
        addq    $40, %r9
        addq    $8, %rcx
        decq    %rdi
        jnz     .Lloop

        addq    $216, %rsp
        ret
        .size spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
