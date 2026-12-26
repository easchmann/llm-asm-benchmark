        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# Check: if 0 < x < tiny -> jump to .Lzero
.macro TCHK addr
        movsd   \addr, %xmm1
        comisd  %xmm14, %xmm1
        jbe     1f
        comisd  %xmm15, %xmm1
        jb      .Lzero
1:
.endm

# out <- 0.5*rho*(u^2+v^2+w^2) + re   (clobbers xmm0)
.macro ENER p, out
        movsd   8(\p), \out
        mulsd   8(\p), \out
        movsd   16(\p), %xmm0
        mulsd   16(\p), %xmm0
        addsd   %xmm0, \out
        movsd   24(\p), %xmm0
        mulsd   24(\p), %xmm0
        addsd   %xmm0, \out
        movsd   .Lhalf(%rip), %xmm0
        mulsd   0(\p), %xmm0
        mulsd   \out, %xmm0
        addsd   48(\p), %xmm0
        movapd  %xmm0, \out
.endm

# F_K -> xmm6..xmm10
.macro FLUXK p, e
        movsd   0(\p), %xmm6
        mulsd   8(\p), %xmm6
        movapd  %xmm6, %xmm7
        mulsd   8(\p), %xmm7
        addsd   32(\p), %xmm7
        movapd  %xmm6, %xmm8
        mulsd   16(\p), %xmm8
        movapd  %xmm6, %xmm9
        mulsd   24(\p), %xmm9
        movapd  \e, %xmm10
        addsd   32(\p), %xmm10
        mulsd   8(\p), %xmm10
.endm

.macro STOREF
        movsd   %xmm6, 0(%r9)
        movsd   %xmm7, 8(%r9)
        movsd   %xmm8, 16(%r9)
        movsd   %xmm9, 24(%r9)
        movsd   %xmm10, 32(%r9)
.endm

spark_riemann:
        movq    %rdx, %r10              # L = qp (cell -1)
        leaq    56(%rsi), %r11          # R = qm (cell 0)
        leaq    1(%rdi), %rdi           # n+1 faces
        movapd  %xmm0, %xmm15           # tiny
        xorpd   %xmm14, %xmm14          # 0.0

.Lloop:
        TCHK    0(%r10)
        TCHK    0(%r11)
        TCHK    32(%r10)
        TCHK    32(%r11)

        # sound speeds
        movsd   40(%r10), %xmm0
        mulsd   32(%r10), %xmm0
        divsd   0(%r10), %xmm0
        sqrtsd  %xmm0, %xmm0            # cL
        movsd   40(%r11), %xmm1
        mulsd   32(%r11), %xmm1
        divsd   0(%r11), %xmm1
        sqrtsd  %xmm1, %xmm1            # cR

        movsd   8(%r10), %xmm2
        subsd   %xmm0, %xmm2
        movsd   8(%r11), %xmm6
        subsd   %xmm1, %xmm6
        minsd   %xmm6, %xmm2            # SL
        movsd   8(%r10), %xmm3
        addsd   %xmm0, %xmm3
        movsd   8(%r11), %xmm6
        addsd   %xmm1, %xmm6
        maxsd   %xmm6, %xmm3            # SR

        ENER    %r10, %xmm4             # EL
        ENER    %r11, %xmm5             # ER

        testq   %r8, %r8
        jz      .Lhllc
        movq    (%rcx), %rax
        orq     8(%rcx), %rax
        jnz     .Lhlle

.Lhllc:
        comisd  %xmm14, %xmm2
        jae     .LFL                    # SL >= 0

        movsd   %xmm3, %xmm11
        subsd   8(%r11), %xmm11         # SR - uR
        movsd   %xmm2, %xmm12
        subsd   8(%r10), %xmm12         # SL - uL
        movsd   0(%r11), %xmm0
        mulsd   8(%r11), %xmm0
        mulsd   %xmm11, %xmm0
        movsd   0(%r10), %xmm1
        mulsd   8(%r10), %xmm1
        mulsd   %xmm12, %xmm1
        subsd   %xmm1, %xmm0
        addsd   32(%r10), %xmm0
        subsd   32(%r11), %xmm0         # numerator
        movsd   0(%r11), %xmm1
        mulsd   %xmm11, %xmm1
        movsd   0(%r10), %xmm13
        mulsd   %xmm12, %xmm13          # rhoL*(SL-uL)
        subsd   %xmm13, %xmm1
        divsd   %xmm1, %xmm0            # qs
        movapd  %xmm0, %xmm1
        subsd   8(%r10), %xmm1          # qs - uL
        mulsd   %xmm1, %xmm13
        addsd   32(%r10), %xmm13        # ps

        comisd  %xmm14, %xmm0
        jae     .LselL
        comisd  %xmm14, %xmm3
        jae     .LselR
        jmp     .LFR
.LselL:
        movq    %r10, %rax
        movapd  %xmm2, %xmm11
        movapd  %xmm4, %xmm12
        jmp     .Lstar
.LselR:
        movq    %r11, %rax
        movapd  %xmm3, %xmm11
        movapd  %xmm5, %xmm12
.Lstar:
        # xmm0 = qs, xmm13 = ps, xmm11 = S, xmm12 = E_K, rax = K
        movapd  %xmm11, %xmm1
        subsd   %xmm0, %xmm1            # d
        movapd  %xmm11, %xmm2
        subsd   8(%rax), %xmm2          # S - u_K
        FLUXK   %rax, %xmm12
        # comp 0
        movsd   0(%rax), %xmm3
        mulsd   %xmm2, %xmm3
        divsd   %xmm1, %xmm3            # Us0
        movapd  %xmm3, %xmm4
        subsd   0(%rax), %xmm4
        mulsd   %xmm11, %xmm4
        addsd   %xmm4, %xmm6
        # comp 1
        movapd  %xmm3, %xmm4
        mulsd   %xmm0, %xmm4
        movsd   0(%rax), %xmm5
        mulsd   8(%rax), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm11, %xmm4
        addsd   %xmm4, %xmm7
        # comp 2
        movsd   0(%rax), %xmm5
        mulsd   16(%rax), %xmm5
        movapd  %xmm5, %xmm4
        mulsd   %xmm2, %xmm4
        divsd   %xmm1, %xmm4
        subsd   %xmm5, %xmm4
        mulsd   %xmm11, %xmm4
        addsd   %xmm4, %xmm8
        # comp 3
        movsd   0(%rax), %xmm5
        mulsd   24(%rax), %xmm5
        movapd  %xmm5, %xmm4
        mulsd   %xmm2, %xmm4
        divsd   %xmm1, %xmm4
        subsd   %xmm5, %xmm4
        mulsd   %xmm11, %xmm4
        addsd   %xmm4, %xmm9
        # comp 4
        movapd  %xmm12, %xmm4
        mulsd   %xmm2, %xmm4
        divsd   %xmm1, %xmm4
        movapd  %xmm13, %xmm5
        mulsd   %xmm0, %xmm5
        movsd   32(%rax), %xmm3
        mulsd   8(%rax), %xmm3
        subsd   %xmm3, %xmm5
        divsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm4
        subsd   %xmm12, %xmm4
        mulsd   %xmm11, %xmm4
        addsd   %xmm4, %xmm10
        STOREF
        jmp     .Lnext

.Lhlle:
        comisd  %xmm14, %xmm2
        ja      .LFL
        comisd  %xmm14, %xmm3
        jb      .LFR
        FLUXK   %r10, %xmm4
        mulsd   %xmm3, %xmm6
        mulsd   %xmm3, %xmm7
        mulsd   %xmm3, %xmm8
        mulsd   %xmm3, %xmm9
        mulsd   %xmm3, %xmm10
        movapd  %xmm3, %xmm11
        mulsd   %xmm2, %xmm11           # SR*SL
        movapd  %xmm3, %xmm12
        subsd   %xmm2, %xmm12           # SR-SL
        # comp 0
        movsd   0(%r11), %xmm0
        mulsd   8(%r11), %xmm0
        mulsd   %xmm2, %xmm0
        subsd   %xmm0, %xmm6
        movsd   0(%r11), %xmm1
        subsd   0(%r10), %xmm1
        mulsd   %xmm11, %xmm1
        addsd   %xmm1, %xmm6
        divsd   %xmm12, %xmm6
        # comp 1
        movsd   0(%r11), %xmm13
        mulsd   8(%r11), %xmm13
        movapd  %xmm13, %xmm0
        mulsd   8(%r11), %xmm0
        addsd   32(%r11), %xmm0
        mulsd   %xmm2, %xmm0
        subsd   %xmm0, %xmm7
        movsd   0(%r10), %xmm1
        mulsd   8(%r10), %xmm1
        movapd  %xmm13, %xmm0
        subsd   %xmm1, %xmm0
        mulsd   %xmm11, %xmm0
        addsd   %xmm0, %xmm7
        divsd   %xmm12, %xmm7
        # comp 2
        movapd  %xmm13, %xmm0
        mulsd   16(%r11), %xmm0
        mulsd   %xmm2, %xmm0
        subsd   %xmm0, %xmm8
        movsd   0(%r11), %xmm0
        mulsd   16(%r11), %xmm0
        movsd   0(%r10), %xmm1
        mulsd   16(%r10), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm11, %xmm0
        addsd   %xmm0, %xmm8
        divsd   %xmm12, %xmm8
        # comp 3
        movapd  %xmm13, %xmm0
        mulsd   24(%r11), %xmm0
        mulsd   %xmm2, %xmm0
        subsd   %xmm0, %xmm9
        movsd   0(%r11), %xmm0
        mulsd   24(%r11), %xmm0
        movsd   0(%r10), %xmm1
        mulsd   24(%r10), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm11, %xmm0
        addsd   %xmm0, %xmm9
        divsd   %xmm12, %xmm9
        # comp 4
        movapd  %xmm5, %xmm0
        addsd   32(%r11), %xmm0
        mulsd   8(%r11), %xmm0
        mulsd   %xmm2, %xmm0
        subsd   %xmm0, %xmm10
        movapd  %xmm5, %xmm0
        subsd   %xmm4, %xmm0
        mulsd   %xmm11, %xmm0
        addsd   %xmm0, %xmm10
        divsd   %xmm12, %xmm10
        STOREF
        jmp     .Lnext

.LFL:
        FLUXK   %r10, %xmm4
        STOREF
        jmp     .Lnext
.LFR:
        FLUXK   %r11, %xmm5
        STOREF
        jmp     .Lnext
.Lzero:
        movsd   %xmm14, 0(%r9)
        movsd   %xmm14, 8(%r9)
        movsd   %xmm14, 16(%r9)
        movsd   %xmm14, 24(%r9)
        movsd   %xmm14, 32(%r9)
.Lnext:
        addq    $56, %r10
        addq    $56, %r11
        addq    $8, %rcx
        addq    $40, %r9
        decq    %rdi
        jnz     .Lloop
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5
        .section .note.GNU-stack,"",@progbits
