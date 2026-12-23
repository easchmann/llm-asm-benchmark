    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    leaq    (,%rdi,8), %r11        # row stride in bytes
    xorq    %rax, %rax             # i = 0
.Louter:
    cmpq    %rdi, %rax
    jge     .Ldone
    xorpd   %xmm2, %xmm2           # tmp accumulator
    xorpd   %xmm3, %xmm3           # y accumulator
    xorq    %r10, %r10             # j = 0
.Linner:
    movsd   (%r8,%r10,8), %xmm6    # x[j]
    movsd   (%rsi,%r10,8), %xmm4
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2
    movsd   (%rdx,%r10,8), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Linner
    movsd   %xmm2, (%rcx,%rax,8)   # tmp[i]
    mulsd   %xmm0, %xmm2           # alpha*tmp
    mulsd   %xmm1, %xmm3           # beta*y
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%rax,8)    # y[i]
    addq    %r11, %rsi
    addq    %r11, %rdx
    incq    %rax
    jmp     .Louter
.Ldone:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
