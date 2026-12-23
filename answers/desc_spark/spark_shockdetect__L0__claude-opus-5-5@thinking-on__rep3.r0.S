# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock

        .section .rodata
        .align 16
.Lhalf:     .double 0.5
.Ltenth:    .double 0.1
        .align 16
.Labsmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask: .quad 0x8000000000000000, 0x8000000000000000

        .text
        .globl spark_shockdetect
        .type spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone
        xorl    %ecx, %ecx              # i = 0
        movq    %rsi, %r8               # r8 -> cell i-1
        movsd   .Lhalf(%rip), %xmm8
        movsd   .Ltenth(%rip), %xmm9
        movapd  .Labsmask(%rip), %xmm10
        movapd  .Lsignmask(%rip), %xmm11

.Lloop:
        # pressures
        movsd   32(%r8), %xmm1          # p(i-1)
        movsd   88(%r8), %xmm2          # p(i)
        movsd   144(%r8), %xmm3         # p(i+1)
        movapd  %xmm1, %xmm4
        minsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4            # minp

        # sound speed cell i-1
        movsd   40(%r8), %xmm5
        mulsd   32(%r8), %xmm5
        movsd   0(%r8), %xmm6
        maxsd   %xmm0, %xmm6            # r > tiny ? r : tiny
        divsd   %xmm6, %xmm5
        sqrtsd  %xmm5, %xmm5            # minc

        # sound speed cell i
        movsd   96(%r8), %xmm6
        mulsd   88(%r8), %xmm6
        movsd   56(%r8), %xmm7
        maxsd   %xmm0, %xmm7
        divsd   %xmm7, %xmm6
        sqrtsd  %xmm6, %xmm6
        minsd   %xmm6, %xmm5

        # sound speed cell i+1
        movsd   152(%r8), %xmm6
        mulsd   144(%r8), %xmm6
        movsd   112(%r8), %xmm7
        maxsd   %xmm0, %xmm7
        divsd   %xmm7, %xmm6
        sqrtsd  %xmm6, %xmm6
        minsd   %xmm6, %xmm5            # minc

        # divv = 0.5*(vx(i+1) - vx(i-1))
        movsd   120(%r8), %xmm6
        subsd   8(%r8), %xmm6
        mulsd   %xmm8, %xmm6

        # gradp = |0.5*(p(i+1) - p(i-1))|
        subsd   %xmm1, %xmm3
        mulsd   %xmm8, %xmm3
        andpd   %xmm10, %xmm3

        # 0.5*minp
        mulsd   %xmm8, %xmm4

        # gradp >= 0.5*minp
        xorl    %eax, %eax
        ucomisd %xmm4, %xmm3
        setae   %al

        # -(0.1*minc) >= divv
        mulsd   %xmm9, %xmm5
        xorpd   %xmm11, %xmm5
        xorl    %r9d, %r9d
        ucomisd %xmm6, %xmm5
        setae   %r9b

        andl    %r9d, %eax
        movq    %rax, (%rdx,%rcx,8)

        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size spark_shockdetect, .-spark_shockdetect
        .section .note.GNU-stack,"",@progbits
