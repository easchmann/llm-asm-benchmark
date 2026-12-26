    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    test    %rdi, %rdi
    jle     .Ldone                  # if n <= 0, return

    xor     %eax, %eax              # i = 0

.Lloop:
    # Load one 64-bit element
    mov     (%rsi,%rax,8), %r8
    popcnt  %r8, %r8
    mov     %r8, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
