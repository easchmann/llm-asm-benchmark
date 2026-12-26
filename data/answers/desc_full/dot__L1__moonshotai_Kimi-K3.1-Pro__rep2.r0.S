    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    # SysV ABI: n = %rdi, x = %rsi, y = %rdx
    # Accumulate in %xmm0, preserving the specified operation order.
    xorpd   %xmm0, %xmm0

.Ldot_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ldot_loop

    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
