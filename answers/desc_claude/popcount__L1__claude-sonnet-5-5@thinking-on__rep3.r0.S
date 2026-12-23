    .text
    .globl popcount
    .type popcount, @function
popcount:
    xorl    %eax, %eax
    testq   %rdi, %rdi
    jle     2f
1:
    xorl    %ecx, %ecx              # break false dependency on popcnt dest
    popcntq (%rsi,%rax,8), %rcx
    movq    %rcx, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      1b
2:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
