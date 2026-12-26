    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack layout:
#   0..39   UL[5]
#   40..79  FL[5]
#   80..119 UR[5]
#   120..159 FR[5]
#   160     tau

.macro TCHK mem
    movsd   \mem, %xmm1
    ucomisd %xmm2, %xmm1
    jbe     1f
    ucomisd %xmm1, %xmm3
    ja      .Lzero
1:
.endm

.macro SIDE ptr, rho, u, v, w, p, c, E, Uo, Fo
    movsd   0(\ptr), \rho
    movsd   8(\ptr), \u
    movsd   16(\ptr), \v
    movsd   24(\ptr), \w
    movsd   32(\ptr), \p
    movsd   40(\ptr), \c
    mulsd   \p, \c
    divsd   \rho, \c
    sqrtsd  \c, \c
    movapd  \u, \E
    mulsd   \u, \E
    movapd  \v, %xmm14
    mulsd   \v, %xmm14
    addsd   %xmm14, \E
    movapd  \w, %xmm14
    mulsd   \w, %xmm14
    addsd   %xmm14, \E
    mulsd   \rho, \E
    mulsd   .Lhalf(%rip), \E
    addsd   48(\ptr), \E
    movsd   \rho, \Uo(%rsp)
    movapd  \rho, %xmm15
    mulsd   \u, %xmm15
    movsd   %xmm15, \Uo+8(%rsp)
    movsd   %xmm15, \Fo(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   \u, %xmm14
    addsd   \p, %xmm14
    movsd   %xmm14, \Fo+8(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   \v, %xmm14
    movsd   %xmm14, \Fo+16(%rsp)
    movapd  %xmm15, %xmm14
    mulsd   \w, %xmm14
    movsd   %xmm14, \Fo+24(%rsp)
    movapd  \rho, %xmm14
    mulsd   \v, %xmm14
    movsd   %xmm14, \Uo+16(%rsp)
    movapd  \rho, %xmm14
    mulsd   \w, %xmm14
    movsd   %xmm14, \Uo+24(%rsp)
    movsd   \E, \Uo+32(%rsp)
    movapd  \E, %xmm14
    addsd   \p, %xmm14
    mulsd   \u, %xmm14
    movsd   %xmm14, \Fo+32(%rsp)
.endm

# xmm5 = q*, xmm3 = p*
.macro STAR rho, u, p, S, N, Uo, Fo
    movapd  \S, %xmm6
    subsd   %xmm5, %xmm6                # D = S - q*
    movapd  \rho, %xmm9
    mulsd   \N, %xmm9
    divsd   %xmm6, %xmm9                # r = rho N / D
    # comp 0
    movapd  %xmm9, %xmm10
    subsd   \Uo(%rsp), %xmm10
    mulsd   \S, %xmm10
    addsd   \Fo(%rsp), %xmm10
    movsd   %xmm10, 0(%r9)
    # comp 1
    movapd  %xmm9, %xmm10
    mulsd   %xmm5, %xmm10
    subsd   \Uo+8(%rsp), %xmm10
    mulsd   \S, %xmm10
    addsd   \Fo+8(%rsp), %xmm10
    movsd   %xmm10, 8(%r9)
    # comp 2
    movsd   \Uo+16(%rsp), %xmm10
    mulsd   \N, %xmm10
    divsd   %xmm6, %xmm10
    subsd   \Uo+16(%rsp), %xmm10
    mulsd   \S, %xmm10
    addsd   \Fo+16(%rsp), %xmm10
    movsd   %xmm10, 16(%r9)
    # comp 3
    movsd   \Uo+24(%rsp), %xmm10
    mulsd   \N, %xmm10
    divsd   %xmm6, %xmm10
    subsd   \Uo+24(%rsp), %xmm10
    mulsd   \S, %xmm10
    addsd   \Fo+24(%rsp), %xmm10
    movsd   %xmm10, 24(%r9)
    # comp 4
    movsd   \Uo+32(%rsp), %xmm10
    mulsd   \N, %xmm10
    movapd  %xmm3, %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm10
    movapd  \p, %xmm2
    mulsd   \u, %xmm2
    subsd   %xmm2, %xmm10
    divsd   %xmm6, %xmm10
    subsd   \Uo+32(%rsp), %xmm10
    mulsd   \S, %xmm10
    addsd   \Fo+32(%rsp), %xmm10
    movsd   %xmm10, 32(%r9)
.endm

.macro COPY off
    movsd   \off(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   \off+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   \off+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   \off+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   \off+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
.endm

spark_riemann:
    subq    $168, %rsp
    movsd   %xmm0, 160(%rsp)
    leaq    1(%rdi), %rax               # face count n+1
    addq    $56, %rsi                   # R = qm cell 0
                                        # L = qp cell -1 (rdx)
.Lloop:
    xorpd   %xmm2, %xmm2
    movsd   160(%rsp), %xmm3
    TCHK    0(%rdx)
    TCHK    32(%rdx)
    TCHK    0(%rsi)
    TCHK    32(%rsi)

    SIDE    %rdx, %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6, 0, 40
    SIDE    %rsi, %xmm7, %xmm8, %xmm9, %xmm10, %xmm11, %xmm12, %xmm13, 80, 120

    # SR -> xmm14, SL -> xmm15
    movapd  %xmm1, %xmm14
    addsd   %xmm5, %xmm14
    movapd  %xmm8, %xmm15
    addsd   %xmm12, %xmm15
    maxsd   %xmm15, %xmm14
    movapd  %xmm1, %xmm15
    subsd   %xmm5, %xmm15
    movapd  %xmm8, %xmm5
    subsd   %xmm12, %xmm5
    minsd   %xmm5, %xmm15

    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %r10
    orq     8(%rcx), %r10
    jnz     .Lhlle

.Lhllc:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm15
    jae     .LcopyFL                    # SL >= 0

    movapd  %xmm15, %xmm12
    subsd   %xmm1, %xmm12               # NL
    movapd  %xmm14, %xmm13
    subsd   %xmm8, %xmm13               # NR
    movsd   88(%rsp), %xmm5
    mulsd   %xmm13, %xmm5               # rhoR uR NR
    movsd   8(%rsp), %xmm6
    mulsd   %xmm12, %xmm6               # rhoL uL NL
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    subsd   %xmm11, %xmm5               # numerator
    movapd  %xmm7, %xmm6
    mulsd   %xmm13, %xmm6               # rhoR NR
    movapd  %xmm0, %xmm2
    mulsd   %xmm12, %xmm2               # rhoL NL
    subsd   %xmm2, %xmm6                # denominator
    divsd   %xmm6, %xmm5                # q*
    movapd  %xmm5, %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm4, %xmm3                # p*

    xorpd   %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    jae     .Lstarleft
    ucomisd %xmm6, %xmm14
    jae     .Lstarright
    jmp     .LcopyFR

.Lstarleft:
    STAR    %xmm0, %xmm1, %xmm4, %xmm15, %xmm12, 0, 40
    jmp     .Lnext

.Lstarright:
    STAR    %xmm7, %xmm8, %xmm11, %xmm14, %xmm13, 80, 120
    jmp     .Lnext

.Lhlle:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm15
    ja      .LcopyFL                    # SL > 0
    ucomisd %xmm14, %xmm5
    ja      .LcopyFR                    # SR < 0
    movapd  %xmm14, %xmm6
    subsd   %xmm15, %xmm6               # SR - SL
    movapd  %xmm14, %xmm12
    mulsd   %xmm15, %xmm12              # SR*SL
    .irp k, 0, 8, 16, 24, 32
    movsd   40+\k(%rsp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   120+\k(%rsp), %xmm1
    mulsd   %xmm15, %xmm1
    subsd   %xmm1, %xmm0
    movsd   80+\k(%rsp), %xmm1
    subsd   \k(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, \k(%r9)
    .endr
    jmp     .Lnext

.LcopyFL:
    COPY    40
    jmp     .Lnext

.LcopyFR:
    COPY    120
    jmp     .Lnext

.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext:
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $8, %rcx
    addq    $40, %r9
    decq    %rax
    jnz     .Lloop

    addq    $168, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
