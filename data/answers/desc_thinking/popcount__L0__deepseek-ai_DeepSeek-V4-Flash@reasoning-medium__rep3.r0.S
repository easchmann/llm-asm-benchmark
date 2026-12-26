    .text
    .globl popcount
    .type popcount, @function
popcount:
    // rdi = n (long), rsi = a (const unsigned long *), rdx = counts (long *)
    // n >= 1

    testq   %rdi, %rdi
    jle     .Lret              // If n <= 0, return (though n >= 1)

.Lloop:
    movq    (%rsi), %rax       // load a[i]
    popcnt  %rax, %rax         // count set bits
    movq    %rax, (%rdx)       // store to counts[i]

    addq    $8, %rsi           // advance pointer a
    addq    $8, %rdx           // advance pointer counts
    decq    %rdi               // --n
    jnz     .Lloop

.Lret:
    ret
    .size popcount, .-popcount
