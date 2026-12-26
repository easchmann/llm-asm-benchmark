        .section .rodata
        .p2align 4
.Labs_mask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
        .double 1.0e-99
.Lone:
        .double 1.0
.Lc085:
        .double 0.85
.Lc010:
        .double 0.10
.Lc075:
        .double 0.75
.Lc050:
        .double 0.50

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Lreturn

        # r8 points to p[i].  Relative to this pointer:
        #   p[i-2]: -112, p[i-1]: -56, p[i]: 0
        #   p[i+1]:   56, p[i+2]: 112
        #   u[i]: -24, u[i+1]: 32, gamma[i]: 8
        leaq    144(%rsi), %r8

        movapd  .Labs_mask(%rip), %xmm8
        movsd   .Ltiny(%rip), %xmm9
        movsd   .Lone(%rip), %xmm10
        movsd   .Lc085(%rip), %xmm11
        movsd   .Lc010(%rip), %xmm12
        movsd   .Lc075(%rip), %xmm13
        movsd   .Lc050(%rip), %xmm14
        xorpd   %xmm15, %xmm15

.Lloop:
        # xmm0 = d1 = abs(p[i+1] - p[i-1])
        movsd   56(%r8), %xmm0
        subsd   -56(%r8), %xmm0
        andpd   %xmm8, %xmm0

        # xmm1 = max(d2, 1e-99)
        movsd   112(%r8), %xmm1
        subsd   -112(%r8), %xmm1
        andpd   %xmm8, %xmm1
        maxsd   %xmm9, %xmm1

        # xmm0 = b, xmm2 = z
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm0
        movsd   0(%r8), %xmm3
        mulsd   8(%r8), %xmm3
        divsd   %xmm3, %xmm2

        # xmm4 = a = max(0, min(1, (0.85 - b) / 0.10))
        movapd  %xmm11, %xmm4
        subsd   %xmm0, %xmm4
        divsd   %xmm12, %xmm4
        minsd   %xmm10, %xmm4
        maxsd   %xmm15, %xmm4

        # Enter the compression branch exactly when u[i+1] < u[i].
        movsd   -24(%r8), %xmm5
        ucomisd 32(%r8), %xmm5
        jbe     .Lstore_one

        # xmm6 = max(a, min(1, (0.75 - z) / 0.50))
        movapd  %xmm13, %xmm6
        subsd   %xmm2, %xmm6
        divsd   %xmm14, %xmm6
        minsd   %xmm10, %xmm6
        maxsd   %xmm4, %xmm6

        # flat[i] = min(1, f)
        minsd   %xmm10, %xmm6
        movsd   %xmm6, (%rdx)
        jmp     .Ladvance

.Lstore_one:
        movsd   %xmm10, (%rdx)

.Ladvance:
        addq    $56, %r8
        addq    $8, %rdx
        decq    %rdi
        jne     .Lloop

.Lreturn:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
