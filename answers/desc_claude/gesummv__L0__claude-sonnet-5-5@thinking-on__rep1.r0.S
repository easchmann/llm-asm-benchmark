    .text
    .globl gesummv
    .type gesummv, @function
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
gesummv:
    xorq    %r10, %r10              # i = 0
.Louter:
    xorpd   %xmm2, %xmm2            # tmp acc
    xorpd   %xmm3, %xmm3            # y acc
    xorq    %rax, %rax              # j = 0
.Linner:
    movsd   (%r8,%rax,8), %xmm4
    movsd   (%rsi,%rax,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    movsd   (%rdx,%rax,8), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Linner
    movsd   %xmm2, (%rcx,%r10,8)    # tmp[i]
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r10,8)     # y[i]
    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
