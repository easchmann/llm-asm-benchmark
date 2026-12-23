    .text
    .globl popcount
    .type popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#  rdi = n (>= 1), rsi = a, rdx = counts
#  Only caller-saved registers are used.

popcount:
    movabsq $0x5555555555555555, %r8     # mask for 2-bit fields
    movabsq $0x3333333333333333, %r9     # mask for 4-bit fields
    movabsq $0x0F0F0F0F0F0F0F0F, %r10    # mask for 8-bit fields
    movabsq $0x0101010101010101, %r11    # multiplier to sum bytes in top byte

.Lloop:
    movq    (%rsi), %rax                 # v = a[i]

    # v = v - ((v >> 1) & 0x5555...)        (2-bit partial counts)
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)   (4-bit counts)
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F...        (8-bit per-byte counts)
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # v = (v * 0x0101...) >> 56             (top byte = total count)
    imulq   %r11, %rax                   # low 64 bits of the product
    shrq    $56, %rax                    # rax is now in [0, 64]

    movq    %rax, (%rdx)                 # counts[i] = count
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop                       # n >= 1 so loop is entered at least once

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
