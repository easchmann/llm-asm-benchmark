    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    xorq    %rcx, %rcx          # rcx = index i = 0

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movq    (%rsi,%rcx,8), %rax # load a[i]
    popcnt  %rax, %rax          # count bits
    movq    %rax, (%rdx,%rcx,8) # store counts[i]

    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
