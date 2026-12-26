        .text
        .globl popcount
        .type popcount, @function

popcount:
        xor     %ecx, %ecx              # i = 0
.Lloop:
        cmp     %rdi, %rcx
        jge     .Ldone
        mov     (%rsi,%rcx,8), %rax
        popcnt  %rax, %rax
        mov     %rax, (%rdx,%rcx,8)
        inc     %rcx
        jmp     .Lloop
.Ldone:
        ret
        .size popcount, .-popcount
