        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function

ni_flattening:
        testq   %rdi, %rdi
        jle     .Lreturn

        # rax points to the seven doubles of cell i.  For cell i:
        #   p[i-2] = -80(rax), p[i-1] = -24(rax), p[i] = 32(rax)
        #   p[i+1] =  88(rax), p[i+2] = 144(rax)
        #   u[i]   =   8(rax), u[i+1] =  64(rax), gamma[i] = 40(rax)
        leaq    112(%rsi), %rax
        movq    %rdi, %rcx

        # Form the denominator 0.85 - 0.75 in double precision.
        movsd   .LC085(%rip), %xmm7
        subsd   .LC075(%rip), %xmm7

.Lloop:
        # The nontrivial expression is needed only when u[i+1] < u[i].
        # Comparing in the opposite order lets JA exclude unordered inputs.
        movsd   8(%rax), %xmm0
        ucomisd 64(%rax), %xmm0
        ja      .Lcompute

        movsd   .LC1(%rip), %xmm0
        movsd   %xmm0, (%rdx)
        jmp     .Ladvance

.Lcompute:
        # xmm0 = Delta p = abs(p[i+1] - p[i-1])
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   .LCabs_mask(%rip), %xmm0

        # xmm2 = max(1e-99, abs(p[i+2] - p[i-2]))
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   .LCabs_mask(%rip), %xmm1
        movsd   .LCeta(%rip), %xmm2
        maxsd   %xmm1, %xmm2

        # xmm3 = b = Delta p / denominator
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3

        # xmm0 = Z = Delta p / (gamma[i] * p[i])
        movsd   32(%rax), %xmm4
        mulsd   40(%rax), %xmm4
        divsd   %xmm4, %xmm0

        # xmm5 = a = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
        movsd   .LC085(%rip), %xmm4
        subsd   %xmm3, %xmm4
        divsd   %xmm7, %xmm4
        movsd   .LC1(%rip), %xmm5
        minsd   %xmm4, %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5

        # xmm4 = max(a, min(1, (0.75 - Z) / (0.75 - 0.25)))
        movsd   .LC075(%rip), %xmm3
        subsd   %xmm0, %xmm3
        divsd   .LC05(%rip), %xmm3
        movsd   .LC1(%rip), %xmm4
        minsd   %xmm3, %xmm4
        maxsd   %xmm5, %xmm4
        movsd   %xmm4, (%rdx)

.Ladvance:
        addq    $56, %rax
        addq    $8, %rdx
        decq    %rcx
        jne     .Lloop

.Lreturn:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 4
.LCabs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC1:
        .double 1.0
.LCeta:
        .double 1.0e-99
.LC085:
        .double 0.85
.LC075:
        .double 0.75
.LC05:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
