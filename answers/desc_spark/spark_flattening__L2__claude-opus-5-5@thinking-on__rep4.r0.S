        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

# f_j for the cell whose record starts at (%rax); result in %xmm6
# offsets: u = +8, p = +32, gamma = +40; cell stride = 56
.macro FLATCOEF
        movapd  %xmm14, %xmm6              # default f = 1
        movsd   64(%rax), %xmm3            # u_{j+1}
        ucomisd -48(%rax), %xmm3           # compare with u_{j-1}
        jae     1f                         # not (u_{j+1} < u_{j-1}) -> f = 1
        movsd   88(%rax), %xmm0            # p_{j+1}
        subsd   -24(%rax), %xmm0           # - p_{j-1}
        andpd   %xmm8, %xmm0               # dp = |...|
        movsd   144(%rax), %xmm1           # p_{j+2}
        subsd   -80(%rax), %xmm1           # - p_{j-2}
        andpd   %xmm8, %xmm1
        maxsd   %xmm9, %xmm1               # max(eta, |...|)
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2               # b
        movapd  %xmm10, %xmm1
        subsd   %xmm2, %xmm1               # 0.85 - b
        divsd   %xmm11, %xmm1              # / (0.85-0.75)
        minsd   %xmm14, %xmm1
        maxsd   %xmm15, %xmm1              # a
        movsd   40(%rax), %xmm2            # gamma
        mulsd   32(%rax), %xmm2            # gamma * p
        divsd   %xmm2, %xmm0               # Z
        movapd  %xmm12, %xmm2
        subsd   %xmm0, %xmm2               # 0.75 - Z
        divsd   %xmm13, %xmm2              # / 0.5
        minsd   %xmm14, %xmm2
        maxsd   %xmm1, %xmm2               # max(a, ...)
        movapd  %xmm2, %xmm6
1:
.endm

spark_flattening:
        movapd  .Labsmask(%rip), %xmm8
        movsd   .Leta(%rip), %xmm9
        movsd   .L085(%rip), %xmm10
        movapd  %xmm10, %xmm11
        subsd   .L075(%rip), %xmm11        # 0.85 - 0.75
        movsd   .L075(%rip), %xmm12
        movsd   .L05(%rip), %xmm13
        movsd   .L1(%rip), %xmm14
        xorpd   %xmm15, %xmm15

        leaq    112(%rsi), %rax            # cell -1
        FLATCOEF
        movapd  %xmm6, %xmm4               # f_{-1}
        addq    $56, %rax                  # cell 0
        FLATCOEF
        movapd  %xmm6, %xmm5               # f_0

        xorl    %ecx, %ecx
.Lloop:
        addq    $56, %rax                  # cell i+1
        FLATCOEF                           # f_{i+1} in xmm6
        movapd  %xmm4, %xmm7
        minsd   %xmm5, %xmm7
        minsd   %xmm6, %xmm7
        movsd   %xmm7, (%rdx,%rcx,8)
        movapd  %xmm5, %xmm4
        movapd  %xmm6, %xmm5
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Leta:  .double 1e-99
.L085:  .double 0.85
.L075:  .double 0.75
.L05:   .double 0.5
.L1:    .double 1.0

        .section .note.GNU-stack,"",@progbits
