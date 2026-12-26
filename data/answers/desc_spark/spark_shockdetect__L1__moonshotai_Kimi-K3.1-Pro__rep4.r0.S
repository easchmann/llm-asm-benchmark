        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

spark_shockdetect:
        # rdi = n, rsi = q, xmm0 = tiny, rdx = shock.
        # r8 points to cell i-1; initially this is cell -1.
        movq    %rsi, %r8
        movq    %rdi, %rcx

        movsd   .Lhalf(%rip), %xmm8
        movsd   .Lneg_tenth(%rip), %xmm9
        movaps  .Labs_mask(%rip), %xmm10

        # xmm5 = c[-1].
        movsd   0(%r8), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   40(%r8), %xmm5
        mulsd   32(%r8), %xmm5
        divsd   %xmm1, %xmm5
        sqrtsd  %xmm5, %xmm5

        # xmm6 = c[0].
        movsd   56(%r8), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   96(%r8), %xmm6
        mulsd   88(%r8), %xmm6
        divsd   %xmm1, %xmm6
        sqrtsd  %xmm6, %xmm6

        .p2align 4
.Lcell_loop:
        # xmm7 = c[i+1].  The right-hand cell is 112 bytes from r8.
        movsd   112(%r8), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   152(%r8), %xmm7
        mulsd   144(%r8), %xmm7
        divsd   %xmm1, %xmm7
        sqrtsd  %xmm7, %xmm7

        # xmm1 = 0.5 * min(p[i-1], p[i], p[i+1]).
        movsd   32(%r8), %xmm1
        minsd   88(%r8), %xmm1
        minsd   144(%r8), %xmm1
        mulsd   %xmm8, %xmm1

        # xmm2 = -(0.1 * min(c[i-1], c[i], c[i+1])).
        movaps  %xmm5, %xmm2
        minsd   %xmm6, %xmm2
        minsd   %xmm7, %xmm2
        mulsd   %xmm9, %xmm2

        # xmm3 = div = 0.5 * (u[i+1] - u[i-1]).
        movsd   120(%r8), %xmm3
        subsd   8(%r8), %xmm3
        mulsd   %xmm8, %xmm3

        # xmm4 = grad = abs(0.5 * (p[i+1] - p[i-1])).
        movsd   144(%r8), %xmm4
        subsd   32(%r8), %xmm4
        mulsd   %xmm8, %xmm4
        andpd   %xmm10, %xmm4

        # Require both grad >= 0.5*pmin and -(0.1*cmin) >= div.
        # UCOMISD also sends an unordered comparison to the zero result.
        xorl    %eax, %eax
        ucomisd %xmm1, %xmm4
        jb      .Lstore_result
        ucomisd %xmm3, %xmm2
        jb      .Lstore_result
        movl    $1, %eax

.Lstore_result:
        movq    %rax, (%rdx)

        # Roll the sound-speed window forward by one cell.
        movaps  %xmm6, %xmm5
        movaps  %xmm7, %xmm6

        addq    $56, %r8
        addq    $8, %rdx
        decq    %rcx
        jne     .Lcell_loop

        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 3
.Lhalf:
        .double 0.5
.Lneg_tenth:
        .double -0.1

        .p2align 4
.Labs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
