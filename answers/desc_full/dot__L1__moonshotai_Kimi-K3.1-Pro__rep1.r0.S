        .text
        .globl  dot
        .type   dot, @function
dot:
        # rdi = n, rsi = x, rdx = y
        # Keep a scalar accumulator so additions occur in the specified order.
        xorpd   %xmm0, %xmm0              # s = 0.0

        testq   %rdi, %rdi
        jle     .Ldot_done

        .p2align 4
.Ldot_loop:
        movsd   (%rsi), %xmm1
        mulsd   (%rdx), %xmm1             # x[i] * y[i]
        addsd   %xmm1, %xmm0              # s += x[i] * y[i]

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ldot_loop

.Ldot_done:
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
