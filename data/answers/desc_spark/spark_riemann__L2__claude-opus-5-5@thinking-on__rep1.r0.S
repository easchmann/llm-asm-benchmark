# spark_riemann: HLLC Riemann solver with an HLLE switch
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

        .section .rodata
        .align 8
.LChalf:
        .double 0.5

        .text

# Jump to .Lzero if 0 < x < tau (x loaded from mem)
.macro CHECK mem
        movsd   \mem, %xmm0
        ucomisd %xmm14, %xmm0
        jbe     1f
        ucomisd %xmm0, %xmm15
        ja      .Lzero
1:
.endm

# HLLE combination: xmm0=FL, xmm1=FR, xmm2=UL, xmm3=UR
.macro HCOMB off
        mulsd   %xmm9, %xmm0
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        subsd   %xmm2, %xmm3
        mulsd   %xmm10, %xmm3
        addsd   %xmm3, %xmm0
        divsd   %xmm11, %xmm0
        movsd   %xmm0, \off(%r9)
.endm

        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        movapd  %xmm0, %xmm15           # tau
        xorpd   %xmm14, %xmm14          # 0.0
        leaq    1(%rdi), %r11           # face count
        leaq    56(%rsi), %rsi          # R pointer (cell 0, qm)
                                        # rdx = L pointer (cell -1, qp)
.Lloop:
        CHECK   (%rdx)
        CHECK   32(%rdx)
        CHECK   (%rsi)
        CHECK   32(%rsi)

        # sound speeds
        movsd   40(%rdx), %xmm0
        mulsd   32(%rdx), %xmm0
        divsd   (%rdx), %xmm0
        sqrtsd  %xmm0, %xmm0            # cL
        movsd   40(%rsi), %xmm1
        mulsd   32(%rsi), %xmm1
        divsd   (%rsi), %xmm1
        sqrtsd  %xmm1, %xmm1            # cR
        movsd   8(%rdx), %xmm2          # uL
        movsd   8(%rsi), %xmm3          # uR
        movapd  %xmm2, %xmm8
        subsd   %xmm0, %xmm8
        movapd  %xmm3, %xmm4
        subsd   %xmm1, %xmm4
        minsd   %xmm4, %xmm8            # SL
        movapd  %xmm2, %xmm9
        addsd   %xmm0, %xmm9
        movapd  %xmm3, %xmm4
        addsd   %xmm1, %xmm4
        maxsd   %xmm4, %xmm9            # SR

        # EL
        mulsd   %xmm2, %xmm2
        movsd   16(%rdx), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm2
        movsd   24(%rdx), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm2
        movsd   (%rdx), %xmm12
        mulsd   .LChalf(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   48(%rdx), %xmm12        # EL
        # ER
        mulsd   %xmm3, %xmm3
        movsd   16(%rsi), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%rsi), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   (%rsi), %xmm13
        mulsd   .LChalf(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   48(%rsi), %xmm13        # ER

        # mode selection
        testq   %r8, %r8
        jz      .Lhllc
        movq    (%rcx), %rax
        orq     8(%rcx), %rax
        jnz     .Lhlle

.Lhllc:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm8
        jae     .LFL                    # SL >= 0

        # q*
        movsd   (%rdx), %xmm0
        movapd  %xmm8, %xmm1
        subsd   8(%rdx), %xmm1          # NL
        mulsd   %xmm1, %xmm0            # rhoL*NL
        movsd   (%rsi), %xmm2
        movapd  %xmm9, %xmm3
        subsd   8(%rsi), %xmm3          # NR
        mulsd   %xmm3, %xmm2            # rhoR*NR
        movsd   (%rsi), %xmm4
        mulsd   8(%rsi), %xmm4
        mulsd   %xmm3, %xmm4            # rhoR uR NR
        movsd   (%rdx), %xmm5
        mulsd   8(%rdx), %xmm5
        mulsd   %xmm1, %xmm5            # rhoL uL NL
        subsd   %xmm5, %xmm4
        addsd   32(%rdx), %xmm4
        subsd   32(%rsi), %xmm4
        subsd   %xmm0, %xmm2            # den
        divsd   %xmm2, %xmm4
        movapd  %xmm4, %xmm10           # q*
        movapd  %xmm10, %xmm11
        subsd   8(%rdx), %xmm11
        mulsd   %xmm0, %xmm11
        addsd   32(%rdx), %xmm11        # p*

        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm10
        jae     .LstarL
        ucomisd %xmm0, %xmm9
        jae     .LstarR
        jmp     .LFR

.LstarL:
        movq    %rdx, %rax
        movapd  %xmm8, %xmm6
        movapd  %xmm12, %xmm7
        jmp     .Lstar
.LstarR:
        movq    %rsi, %rax
        movapd  %xmm9, %xmm6
        movapd  %xmm13, %xmm7
.Lstar:
        movsd   (%rax), %xmm0           # rho
        movsd   8(%rax), %xmm1          # u
        movapd  %xmm6, %xmm2
        subsd   %xmm1, %xmm2            # N
        movapd  %xmm6, %xmm3
        subsd   %xmm10, %xmm3           # D
        movapd  %xmm0, %xmm12
        mulsd   %xmm1, %xmm12           # m = rho*u
        # comp 0
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4
        divsd   %xmm3, %xmm4            # r
        movapd  %xmm4, %xmm5
        subsd   %xmm0, %xmm5
        mulsd   %xmm6, %xmm5
        addsd   %xmm12, %xmm5
        movsd   %xmm5, (%r9)
        # comp 1
        mulsd   %xmm10, %xmm4
        subsd   %xmm12, %xmm4
        mulsd   %xmm6, %xmm4
        movapd  %xmm12, %xmm5
        mulsd   %xmm1, %xmm5
        addsd   32(%rax), %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 8(%r9)
        # comp 2
        movsd   16(%rax), %xmm4
        mulsd   %xmm0, %xmm4
        movapd  %xmm4, %xmm5
        mulsd   %xmm2, %xmm5
        divsd   %xmm3, %xmm5
        subsd   %xmm4, %xmm5
        mulsd   %xmm6, %xmm5
        movsd   16(%rax), %xmm4
        mulsd   %xmm12, %xmm4
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 16(%r9)
        # comp 3
        movsd   24(%rax), %xmm4
        mulsd   %xmm0, %xmm4
        movapd  %xmm4, %xmm5
        mulsd   %xmm2, %xmm5
        divsd   %xmm3, %xmm5
        subsd   %xmm4, %xmm5
        mulsd   %xmm6, %xmm5
        movsd   24(%rax), %xmm4
        mulsd   %xmm12, %xmm4
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 24(%r9)
        # comp 4
        movsd   32(%rax), %xmm4         # p
        movapd  %xmm7, %xmm5
        mulsd   %xmm2, %xmm5            # E*N
        movapd  %xmm11, %xmm13
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm5           # + p* q*
        movapd  %xmm4, %xmm13
        mulsd   %xmm1, %xmm13
        subsd   %xmm13, %xmm5           # - p u
        divsd   %xmm3, %xmm5
        subsd   %xmm7, %xmm5
        mulsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 32(%r9)
        jmp     .Lnext

.LFL:
        movq    %rdx, %rax
        movapd  %xmm12, %xmm7
        jmp     .Lplain
.LFR:
        movq    %rsi, %rax
        movapd  %xmm13, %xmm7
.Lplain:
        movsd   (%rax), %xmm0
        movsd   8(%rax), %xmm1
        movapd  %xmm0, %xmm2
        mulsd   %xmm1, %xmm2            # m
        movsd   %xmm2, (%r9)
        movapd  %xmm2, %xmm3
        mulsd   %xmm1, %xmm3
        addsd   32(%rax), %xmm3
        movsd   %xmm3, 8(%r9)
        movapd  %xmm2, %xmm3
        mulsd   16(%rax), %xmm3
        movsd   %xmm3, 16(%r9)
        movapd  %xmm2, %xmm3
        mulsd   24(%rax), %xmm3
        movsd   %xmm3, 24(%r9)
        movsd   32(%rax), %xmm3
        addsd   %xmm7, %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm3, 32(%r9)
        jmp     .Lnext

.Lhlle:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm8
        ja      .LFL                    # SL > 0
        ucomisd %xmm9, %xmm0
        ja      .LFR                    # SR < 0
        movapd  %xmm9, %xmm10
        mulsd   %xmm8, %xmm10           # SR*SL
        movapd  %xmm9, %xmm11
        subsd   %xmm8, %xmm11           # SR-SL

        movsd   (%rdx), %xmm2
        movsd   8(%rdx), %xmm6          # uL
        movapd  %xmm2, %xmm4
        mulsd   %xmm6, %xmm4            # mL
        movsd   (%rsi), %xmm3
        movsd   8(%rsi), %xmm7          # uR
        movapd  %xmm3, %xmm5
        mulsd   %xmm7, %xmm5            # mR
        movapd  %xmm4, %xmm0
        movapd  %xmm5, %xmm1
        HCOMB   0

        movapd  %xmm4, %xmm0
        mulsd   %xmm6, %xmm0
        addsd   32(%rdx), %xmm0
        movapd  %xmm5, %xmm1
        mulsd   %xmm7, %xmm1
        addsd   32(%rsi), %xmm1
        movapd  %xmm4, %xmm2
        movapd  %xmm5, %xmm3
        HCOMB   8

        movsd   16(%rdx), %xmm2
        movapd  %xmm2, %xmm0
        mulsd   %xmm4, %xmm0
        mulsd   (%rdx), %xmm2
        movsd   16(%rsi), %xmm3
        movapd  %xmm3, %xmm1
        mulsd   %xmm5, %xmm1
        mulsd   (%rsi), %xmm3
        HCOMB   16

        movsd   24(%rdx), %xmm2
        movapd  %xmm2, %xmm0
        mulsd   %xmm4, %xmm0
        mulsd   (%rdx), %xmm2
        movsd   24(%rsi), %xmm3
        movapd  %xmm3, %xmm1
        mulsd   %xmm5, %xmm1
        mulsd   (%rsi), %xmm3
        HCOMB   24

        movsd   32(%rdx), %xmm0
        addsd   %xmm12, %xmm0
        mulsd   %xmm6, %xmm0
        movsd   32(%rsi), %xmm1
        addsd   %xmm13, %xmm1
        mulsd   %xmm7, %xmm1
        movapd  %xmm12, %xmm2
        movapd  %xmm13, %xmm3
        HCOMB   32
        jmp     .Lnext

.Lzero:
        movsd   %xmm14, (%r9)
        movsd   %xmm14, 8(%r9)
        movsd   %xmm14, 16(%r9)
        movsd   %xmm14, 24(%r9)
        movsd   %xmm14, 32(%r9)

.Lnext:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $8, %rcx
        addq    $40, %r9
        decq    %r11
        jnz     .Lloop
        ret
        .size   spark_riemann, .-spark_riemann

        .section .note.GNU-stack,"",@progbits
