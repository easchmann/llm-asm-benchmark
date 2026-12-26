    .globl popcount
    .type popcount, @function

popcount:
    mov     rcx, rdi          # rcx = n (loop counter)
.Lloop:
    mov     rax, [rsi]        # load 64-bit element from a
    popcnt  rax, rax          # count set bits
    mov     [rdx], rax        # store popcount into counts
    add     rsi, 8            # a += sizeof(unsigned long)
    add     rdx, 8            # counts += sizeof(long)
    dec     rcx               # n--
    jnz     .Lloop
    ret
