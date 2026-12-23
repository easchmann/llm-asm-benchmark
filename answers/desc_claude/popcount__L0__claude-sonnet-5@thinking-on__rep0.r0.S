    .text
    .globl popcount
    .type popcount,@function

popcount:
    xor     %rax, %rax        # i = 0
.Lloop:
    cmp     %rdi, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %rcx
    popcnt  %rcx, %rcx
    movq    %rcx, (%rdx,%rax,8)
    inc     %rax
    jmp     .Lloop
.Ldone:
    ret

    .size popcount, .-popcount
