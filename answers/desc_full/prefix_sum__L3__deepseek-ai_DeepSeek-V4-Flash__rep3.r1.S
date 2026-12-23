    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    test    %rdi, %rdi
    jle     .Ldone
    xorl    %eax, %eax
    xorl    %r8d, %r8d
.Lloop:
    movq    (%rsi,%r8,8), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
