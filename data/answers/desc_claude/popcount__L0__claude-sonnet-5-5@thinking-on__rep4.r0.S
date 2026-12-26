    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
# Uses a SWAR popcount, so no POPCNT instruction is required.
popcount:
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    movabs $0x0101010101010101, %r11
1:
    mov     (%rsi), %rax
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax
    mov     %rax, %rcx
    and     %r9, %rax
    shr     $2, %rcx
    and     %r9, %rcx
    add     %rcx, %rax
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax
    imul    %r11, %rax
    shr     $56, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     1b
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
