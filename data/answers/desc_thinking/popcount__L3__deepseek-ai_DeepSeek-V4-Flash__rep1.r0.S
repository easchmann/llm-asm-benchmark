    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    test    %rdi, %rdi
    jle     .Ldone                # if n <= 0, return

    xor     %ecx, %ecx            # index i = 0
    vpxor   %ymm0, %ymm0, %ymm0   # zero accumulator for bit counting (not strictly needed, but used later)

.Lloop:
    # load one 64-bit value from a[i]
    movq    (%rsi,%rcx,8), %rax

    # popcount for one register using popcnt instruction (SSE4.2, but allowed)
    popcnt  %rax, %rax

    # store result to counts[i]
    movq    %rax, (%rdx,%rcx,8)

    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
