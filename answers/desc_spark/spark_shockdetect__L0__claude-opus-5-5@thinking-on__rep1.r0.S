# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

        .section .rodata
        .align 16
.Lhalf:   .double 0.5
.Ltenth:  .double 0.1
.Ldblmax: .quad 0x7FEFFFFFFFFFFFFF
        .align 16
.Labsmask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lsignmask: .quad 0x8000000000000000, 0x8000000000000000

        .text
        .globl spark_shockdetect
        .type spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        movsd   .Lhalf(%rip), %xmm8
        movsd   .Ltenth(%rip), %xmm9
        movapd  .Labsmask(%rip), %xmm10
        movapd  .Lsignmask(%rip), %xmm11
        movsd   .Ldblmax(%rip), %xmm12

        xorl    %ecx, %ecx              # i = 0
        movq    %rsi, %rax              # rax = &Q(i-1, 0)

.Lloop:
        movapd  %xmm12, %xmm3           # minc = DBL_MAX
        movapd  %xmm12, %xmm4           # minp = DBL_MAX

        # cell i-1 (offset 0)
        movsd   0(%rax), %xmm1
        maxsd   %xmm0, %xmm1            # r > tiny ? r : tiny
        movsd   40(%rax), %xmm2
        mulsd   32(%rax), %xmm2         # gamma * p
        divsd   %xmm1, %xmm2
        sqrtsd  %xmm2, %xmm2
        minsd   32(%rax), %xmm4
        minsd   %xmm2, %xmm3

        # cell i (offset 56)
        movsd   56(%rax), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   96(%rax), %xmm2
        mulsd   88(%rax), %xmm2
        divsd   %xmm1, %xmm2
        sqrtsd  %xmm2, %xmm2
        minsd   88(%rax), %xmm4
        minsd   %xmm2, %xmm3

        # cell i+1 (offset 112)
        movsd   112(%rax), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   152(%rax), %xmm2
        mulsd   144(%rax), %xmm2
        divsd   %xmm1, %xmm2
        sqrtsd  %xmm2, %xmm2
        minsd   144(%rax), %xmm4
        minsd   %xmm2, %xmm3

        # divv = 0.5 * (velx(i+1) - velx(i-1))
        movsd   120(%rax), %xmm5
        subsd   8(%rax), %xmm5
        mulsd   %xmm8, %xmm5

        # gradp = |0.5 * (p(i+1) - p(i-1))|
        movsd   144(%rax), %xmm6
        subsd   32(%rax), %xmm6
        mulsd   %xmm8, %xmm6
        andpd   %xmm10, %xmm6

        # 0.5 * minp
        mulsd   %xmm8, %xmm4
        # -(0.1 * minc)
        mulsd   %xmm9, %xmm3
        xorpd   %xmm11, %xmm3

        xorl    %r8d, %r8d
        xorl    %r9d, %r9d
        ucomisd %xmm4, %xmm6            # gradp >= 0.5*minp
        setae   %r8b
        ucomisd %xmm5, %xmm3            # -(0.1*minc) >= divv
        setae   %r9b
        andl    %r9d, %r8d
        movq    %r8, (%rdx,%rcx,8)

        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size spark_shockdetect, .-spark_shockdetect
        .section .note.GNU-stack,"",@progbits
