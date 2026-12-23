# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

        .section .rodata
        .align 16
.Lhalf:     .double 0.5, 0.5
.Ltenth:    .double 0.1, 0.1
.Labsmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask: .quad 0x8000000000000000, 0x8000000000000000

        .text
        .globl spark_shockdetect
        .type spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        movapd  %xmm0, %xmm1                # xmm1 = tau
        movsd   .Lhalf(%rip), %xmm8         # 0.5
        movsd   .Ltenth(%rip), %xmm9        # 0.1
        movapd  .Labsmask(%rip), %xmm10
        movapd  .Lsignmask(%rip), %xmm11

        # c for cell -1 (at q)
        movsd   40(%rsi), %xmm2
        mulsd   32(%rsi), %xmm2
        movsd   (%rsi), %xmm0
        maxsd   %xmm1, %xmm0
        divsd   %xmm0, %xmm2
        sqrtsd  %xmm2, %xmm2                # xmm2 = c_prev

        # c for cell 0 (at q+56)
        movsd   96(%rsi), %xmm3
        mulsd   88(%rsi), %xmm3
        movsd   56(%rsi), %xmm0
        maxsd   %xmm1, %xmm0
        divsd   %xmm0, %xmm3
        sqrtsd  %xmm3, %xmm3                # xmm3 = c_cur

        leaq    56(%rsi), %rax              # rax -> cell i (i = 0)
        xorq    %rcx, %rcx                  # i

.Lloop:
        # c for cell i+1 at 56(%rax)
        movsd   96(%rax), %xmm7
        mulsd   88(%rax), %xmm7
        movsd   56(%rax), %xmm0
        maxsd   %xmm1, %xmm0
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7                # xmm7 = c_next

        # pmin
        movsd   -24(%rax), %xmm12           # p_{i-1}
        minsd   32(%rax), %xmm12            # p_i
        minsd   88(%rax), %xmm12            # p_{i+1}
        mulsd   %xmm8, %xmm12               # 0.5*pmin

        # G = |0.5*(p_{i+1}-p_{i-1})|
        movsd   88(%rax), %xmm14
        subsd   -24(%rax), %xmm14
        mulsd   %xmm8, %xmm14
        andpd   %xmm10, %xmm14

        # cond1: 0.5*pmin <= G
        cmplesd %xmm14, %xmm12              # xmm12 = (0.5pmin <= G)

        # cmin
        movapd  %xmm2, %xmm13
        minsd   %xmm3, %xmm13
        minsd   %xmm7, %xmm13
        mulsd   %xmm9, %xmm13
        xorpd   %xmm11, %xmm13              # -0.1*cmin

        # D = 0.5*(u_{i+1}-u_{i-1})
        movsd   64(%rax), %xmm15
        subsd   -48(%rax), %xmm15
        mulsd   %xmm8, %xmm15

        # cond2: D <= -0.1*cmin
        cmplesd %xmm13, %xmm15

        andpd   %xmm12, %xmm15
        movq    %xmm15, %r8
        andq    $1, %r8
        movq    %r8, (%rdx,%rcx,8)

        # rotate
        movapd  %xmm3, %xmm2
        movapd  %xmm7, %xmm3

        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size spark_shockdetect, .-spark_shockdetect
        .section .note.GNU-stack,"",@progbits
