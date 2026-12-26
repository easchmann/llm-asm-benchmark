    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    xorl    %r10d, %r10d            # i = 0
.Louter:
    cmpq    %rdi, %r10
    jge     .Ldone
    xorpd   %xmm2, %xmm2            # tmp accumulator
    xorpd   %xmm3, %xmm3            # y accumulator
    xorl    %eax, %eax              # j = 0
.Linner:
    movsd   (%r8,%rax,8), %xmm4     # x[j]
    movsd   (%rsi), %xmm5           # A[i*n+j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    movsd   (%rdx), %xmm6           # B[i*n+j]
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3
    addq    $8, %rsi
    addq    $8, %rdx
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Linner
    movsd   %xmm2, (%rcx,%r10,8)    # tmp[i]
    mulsd   %xmm0, %xmm2            # alpha * tmp
    mulsd   %xmm1, %xmm3            # beta * y
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r10,8)     # y[i]
    incq    %r10
    jmp     .Louter
.Ldone:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
