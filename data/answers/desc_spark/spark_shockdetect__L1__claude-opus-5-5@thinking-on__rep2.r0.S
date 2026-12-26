# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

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
        movsd   .Lhalf(%rip), %xmm14
        movsd   .Ltenth(%rip), %xmm13
        movapd  .Labsmask(%rip), %xmm12
        movapd  .Lsignmask(%rip), %xmm11

        # c(-1) -> xmm8
        movsd   40(%rsi), %xmm8
        mulsd   32(%rsi), %xmm8
        movsd   0(%rsi), %xmm2
        maxsd   %xmm0, %xmm2
        divsd   %xmm2, %xmm8
        sqrtsd  %xmm8, %xmm8

        # c(0) -> xmm9
        movsd   96(%rsi), %xmm9
        mulsd   88(%rsi), %xmm9
        movsd   56(%rsi), %xmm2
        maxsd   %xmm0, %xmm2
        divsd   %xmm2, %xmm9
        sqrtsd  %xmm9, %xmm9

        lea     56(%rsi), %r8           # pointer to cell 0
        xorl    %ecx, %ecx
.Lloop:
        # c(i+1) -> xmm10
        movsd   96(%r8), %xmm10
        mulsd   88(%r8), %xmm10
        movsd   56(%r8), %xmm2
        maxsd   %xmm0, %xmm2
        divsd   %xmm2, %xmm10
        sqrtsd  %xmm10, %xmm10

        # cmin -> xmm1
        movapd  %xmm8, %xmm1
        minsd   %xmm9, %xmm1
        minsd   %xmm10, %xmm1

        # pmin -> xmm3
        movsd   -24(%r8), %xmm3
        minsd   32(%r8), %xmm3
        minsd   88(%r8), %xmm3
        mulsd   %xmm14, %xmm3           # 0.5*pmin

        # grad -> xmm4
        movsd   88(%r8), %xmm4
        subsd   -24(%r8), %xmm4
        mulsd   %xmm14, %xmm4
        andpd   %xmm12, %xmm4

        # div -> xmm5
        movsd   64(%r8), %xmm5
        subsd   -48(%r8), %xmm5
        mulsd   %xmm14, %xmm5

        # -(0.1*cmin) -> xmm1
        mulsd   %xmm13, %xmm1
        xorpd   %xmm11, %xmm1

        comisd  %xmm3, %xmm4            # grad >= 0.5*pmin
        setae   %al
        comisd  %xmm5, %xmm1            # -(0.1*cmin) >= div
        setae   %r9b
        andb    %r9b, %al
        movzbl  %al, %eax
        movq    %rax, (%rdx,%rcx,8)

        movapd  %xmm9, %xmm8
        movapd  %xmm10, %xmm9
        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

        ret
        .size spark_shockdetect, .-spark_shockdetect
        .section .note.GNU-stack,"",@progbits
