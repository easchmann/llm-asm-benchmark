.section .text
.globl popcount
.type popcount, @function
popcount:
    mov %rdi, %rcx                # n -> loop counter
    test %rcx, %rcx
    jz 1f
.Loop:
    popcnt (%rsi), %rax           # population count of *a
    mov %rax, (%rdx)              # store to *counts
    add $8, %rsi                  # advance a
    add $8, %rdx                  # advance counts
    dec %rcx
    jnz .Loop
1:
    ret
.size popcount, .-popcount
