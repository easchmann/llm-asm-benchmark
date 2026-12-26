    .text
    .globl syrk
    .type syrk, @function
syrk:
    # rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    xorl    %r8d, %r8d              # i = 0
    movq    %rcx, %r11              # pointer to row i of A
.Louter:
    movq    %rcx, %rax              # pointer to row j of A (j = 0)
    xorl    %r9d, %r9d              # j = 0
.Linner:
    xorpd   %xmm2, %xmm2            # dot = 0
    xorl    %r10d, %r10d            # k = 0
.Lk:
    movsd   (%r11,%r10,8), %xmm3
    mulsd   (%rax,%r10,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %r10
    cmpq    %rsi, %r10
    jne     .Lk
    mulsd   %xmm0, %xmm2            # alpha * dot
    movsd   (%rdx,%r9,8), %xmm3
    mulsd   %xmm1, %xmm3            # beta * C
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%r9,8)
    leaq    (%rax,%rsi,8), %rax     # next row j
    incq    %r9
    cmpq    %r8, %r9
    jle     .Linner
    incq    %r8
    leaq    (%r11,%rsi,8), %r11     # next row i of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of C
    cmpq    %rdi, %r8
    jl      .Louter
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
