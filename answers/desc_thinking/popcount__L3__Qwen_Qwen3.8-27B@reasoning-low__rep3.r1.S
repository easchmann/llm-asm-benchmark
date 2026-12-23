    .globl popcount
    .type popcount, @function

popcount:
    movq    %rdi, %rcx          # rcx = n (loop counter)
.Lloop:
    movq    (%rsi), %rax        # load 64-bit element from a
    popcntq %rax, %rax          # count set bits
    movq    %rax, (%rdx)        # store popcount into counts
    addq    $8, %rsi            # a += sizeof(unsigned long)
    addq    $8, %rdx            # counts += sizeof(long)
    decq    %rcx                # n--
    jnz     .Lloop
    ret
