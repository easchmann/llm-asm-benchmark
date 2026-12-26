# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:
        .quad 0x8000000000000000, 0x8000000000000000
.Lhalf:
        .double 0.5
.Ltenth:
        .double 0.1

        .text
        .globl spark_shockdetect
        .type spark_shockdetect, @function
spark_shockdetect:
        movapd  .Labsmask(%rip), %xmm12
        movapd  .Lsignmask(%rip), %xmm13
        movsd   .Lhalf(%rip), %xmm14
        movsd   .Ltenth(%rip), %xmm15

        leaq    56(%rsi), %r8           # r8 -> cell 0

        # cell -1: p_prev (xmm1), c_prev (xmm3)
        movsd   -24(%r8), %xmm1         # p[-1]
        movsd   -56(%r8), %xmm5         # rho[-1]
        maxsd   %xmm0, %xmm5
        movsd   -16(%r8), %xmm3         # gamma[-1]
        mulsd   %xmm1, %xmm3
        divsd   %xmm5, %xmm3
        sqrtsd  %xmm3, %xmm3

        # cell 0: p_cur (xmm2), c_cur (xmm4)
        movsd   32(%r8), %xmm2
        movsd   0(%r8), %xmm5
        maxsd   %xmm0, %xmm5
        movsd   40(%r8), %xmm4
        mulsd   %xmm2, %xmm4
        divsd   %xmm5, %xmm4
        sqrtsd  %xmm4, %xmm4

        xorl    %ecx, %ecx              # i = 0
.Lloop:
        # cell i+1: p_next (xmm7), c_next (xmm6)
        movsd   88(%r8), %xmm7          # p[i+1]
        movsd   56(%r8), %xmm5          # rho[i+1]
        maxsd   %xmm0, %xmm5
        movsd   96(%r8), %xmm6          # gamma[i+1]
        mulsd   %xmm7, %xmm6
        divsd   %xmm5, %xmm6
        sqrtsd  %xmm6, %xmm6

        # pmin
        movapd  %xmm1, %xmm8
        minsd   %xmm2, %xmm8
        minsd   %xmm7, %xmm8
        # cmin
        movapd  %xmm3, %xmm9
        minsd   %xmm4, %xmm9
        minsd   %xmm6, %xmm9

        # div = 0.5*(u[i+1]-u[i-1])
        movsd   64(%r8), %xmm10
        subsd   -48(%r8), %xmm10
        mulsd   %xmm14, %xmm10

        # grad = |0.5*(p[i+1]-p[i-1])|
        movapd  %xmm7, %xmm11
        subsd   %xmm1, %xmm11
        mulsd   %xmm14, %xmm11
        andpd   %xmm12, %xmm11

        # thresholds
        mulsd   %xmm14, %xmm8           # 0.5*pmin
        mulsd   %xmm15, %xmm9           # 0.1*cmin
        xorpd   %xmm13, %xmm9           # -(0.1*cmin)

        xorl    %eax, %eax
        ucomisd %xmm8, %xmm11           # grad >= 0.5*pmin ?
        jb      .Lstore
        ucomisd %xmm10, %xmm9           # -(0.1*cmin) >= div ?
        jb      .Lstore
        movl    $1, %eax
.Lstore:
        movq    %rax, (%rdx,%rcx,8)

        # shift window
        movapd  %xmm2, %xmm1
        movapd  %xmm7, %xmm2
        movapd  %xmm4, %xmm3
        movapd  %xmm6, %xmm4

        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

        ret
        .size spark_shockdetect, .-spark_shockdetect

        .section .note.GNU-stack,"",@progbits
