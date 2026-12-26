    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
.Lpopcount_loop:
    movq    (%rsi), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lpopcount_loop
    ret
