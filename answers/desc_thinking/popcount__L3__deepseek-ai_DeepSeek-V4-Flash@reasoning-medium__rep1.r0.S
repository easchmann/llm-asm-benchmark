    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
.Lloop:
    movq (%rsi), %rax
    popcntq %rax, %rcx      # count set bits in 64-bit word
    movq %rcx, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop
    ret
.size popcount, .-popcount
