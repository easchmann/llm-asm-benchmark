    .text
    .globl dot
    .type dot, @function
dot:
    # double s = 0.0
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax              # i = 0

    .p2align 4
.Ldot_loop:
    movsd   (%rsi,%rax,8), %xmm1     # x[i]
    mulsd   (%rdx,%rax,8), %xmm1     # x[i] * y[i]
    addsd   %xmm1, %xmm0             # s += x[i] * y[i]

    incq    %rax
    cmpq    %rdi, %rax
    jne     .Ldot_loop               # n is at least 1

    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
