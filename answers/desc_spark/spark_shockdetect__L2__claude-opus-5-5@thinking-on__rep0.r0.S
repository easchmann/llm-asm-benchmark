# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
# Cell j (j = -1 .. n) starts at q + 56*(j+1).
# Offsets inside a cell: rho 0, u 8, v 16, w 24, p 32, gamma 40, e 48

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        movsd   .Lhalf(%rip), %xmm8         # 0.5
        movsd   .Lmtenth(%rip), %xmm9       # -0.1
        movsd   .Labsmask(%rip), %xmm10     # abs mask

        # c_{-1} -> xmm1
        movsd   0(%rsi), %xmm4
        maxsd   %xmm0, %xmm4
        movsd   40(%rsi), %xmm1
        mulsd   32(%rsi), %xmm1
        divsd   %xmm4, %xmm1
        sqrtsd  %xmm1, %xmm1

        # c_0 -> xmm2
        movsd   56(%rsi), %xmm4
        maxsd   %xmm0, %xmm4
        movsd   96(%rsi), %xmm2
        mulsd   88(%rsi), %xmm2
        divsd   %xmm4, %xmm2
        sqrtsd  %xmm2, %xmm2

        movq    %rsi, %r8                   # r8 -> cell i-1
        xorq    %rcx, %rcx                  # i = 0
.Lloop:
        # c_{i+1} -> xmm3 (cell at r8+112)
        movsd   112(%r8), %xmm4
        maxsd   %xmm0, %xmm4
        movsd   152(%r8), %xmm3
        mulsd   144(%r8), %xmm3
        divsd   %xmm4, %xmm3
        sqrtsd  %xmm3, %xmm3

        # c_min -> xmm5
        movapd  %xmm1, %xmm5
        minsd   %xmm2, %xmm5
        minsd   %xmm3, %xmm5

        # p_min -> xmm6
        movsd   32(%r8), %xmm6
        minsd   88(%r8), %xmm6
        minsd   144(%r8), %xmm6
        mulsd   %xmm8, %xmm6                # 0.5*p_min

        # G -> xmm7
        movsd   144(%r8), %xmm7
        subsd   32(%r8), %xmm7
        mulsd   %xmm8, %xmm7
        andpd   %xmm10, %xmm7

        # D -> xmm4
        movsd   120(%r8), %xmm4
        subsd   8(%r8), %xmm4
        mulsd   %xmm8, %xmm4

        mulsd   %xmm9, %xmm5                # -0.1*c_min

        xorl    %eax, %eax
        xorl    %r9d, %r9d
        ucomisd %xmm6, %xmm7                # G >= 0.5*pmin
        setae   %al
        ucomisd %xmm4, %xmm5                # -0.1*cmin >= D
        setae   %r9b
        andl    %r9d, %eax
        movq    %rax, (%rdx,%rcx,8)

        movapd  %xmm2, %xmm1
        movapd  %xmm3, %xmm2
        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lhalf:
        .double 0.5
.Lmtenth:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
