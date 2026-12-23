    .text
    .arch x86-64
    .arch .sse4.2          // enable POPCNT instruction

    .globl popcount
    .type popcount, @function
popcount:
    // rdi = n, rsi = a, rdx = counts
    movq    %rdi, %rcx      // rcx = n
    testq   %rcx, %rcx
    jle     .Ldone          // if n <= 0, return

.Lloop:
    movq    (%rsi), %rax    // load a[i]
    popcnt  %rax, %rax      // count number of set bits in rax
    movq    %rax, (%rdx)    // store to counts[i]

    addq    $8, %rsi        // advance pointer to next element
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret
.size popcount, .-popcount
