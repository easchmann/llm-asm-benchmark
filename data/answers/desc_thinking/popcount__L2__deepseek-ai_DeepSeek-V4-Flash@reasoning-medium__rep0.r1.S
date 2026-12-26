    .text
    .arch .sse4.2          // enable POPCNT instruction
    .globl popcount
    .type popcount, @function
popcount:
    movq    %rdi, %rcx      // rcx = n
.Lloop:
    movq    (%rsi), %rax    // load a[i]
    popcnt  %rax, %rax      // count set bits
    movq    %rax, (%rdx)    // store to counts[i]

    addq    $8, %rsi        // advance to next element
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop

    ret
.size popcount, .-popcount
