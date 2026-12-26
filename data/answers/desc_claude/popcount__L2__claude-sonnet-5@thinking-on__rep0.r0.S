    .text
    .globl popcount
    .type popcount, @function

popcount:
    xor     %rcx, %rcx
.Lloop:
    movq    (%rsi,%rcx,8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
    ret

    .size popcount, .-popcount
