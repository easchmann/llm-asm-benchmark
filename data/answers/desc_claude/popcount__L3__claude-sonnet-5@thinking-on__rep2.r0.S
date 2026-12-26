        .text
        .globl popcount
        .type popcount, @function

popcount:
        # rdi = n, rsi = a, rdx = counts
        xor     %rcx, %rcx              # index = 0

.Lloop:
        cmp     %rcx, %rdi
        je      .Ldone

        movq    (%rsi,%rcx,8), %rax     # load a[i]
        popcnt  %rax, %rax               # count set bits
        movq    %rax, (%rdx,%rcx,8)     # store counts[i]

        inc     %rcx
        jmp     .Lloop

.Ldone:
        ret

        .size popcount, .-popcount
