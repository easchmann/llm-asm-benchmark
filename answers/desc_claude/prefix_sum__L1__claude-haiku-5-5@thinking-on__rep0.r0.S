    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    xorl    %ecx, %ecx
    xorl    %eax, %eax
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lloop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size  prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
