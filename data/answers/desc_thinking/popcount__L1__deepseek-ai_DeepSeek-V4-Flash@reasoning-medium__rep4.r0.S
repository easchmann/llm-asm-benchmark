.globl popcount
popcount:
    xor %rax, %rax              # i = 0

.Lloop:
    cmp %rdi, %rax              # if (i >= n) break
    jge .Lend

    movq (%rsi,%rax,8), %rcx    # load a[i]
    popcnt %rcx, %rcx           # count set bits in a[i]
    movq %rcx, (%rdx,%rax,8)    # store to counts[i]

    inc %rax                    # i++
    jmp .Lloop

.Lend:
    ret
