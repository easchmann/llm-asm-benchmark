    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    xor     %r10d, %r10d            # i = 0

.Lloop:
    cmp     %rdi, %r10              # if i >= n, done
    jge     .Ldone

    mov     (%rsi,%r10,8), %rax     # rax = a[i]
    popcnt  %rax, %rax              # rax = popcount(a[i])

    mov     %rax, (%rdx,%r10,8)     # counts[i] = result

    inc     %r10
    jmp     .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
