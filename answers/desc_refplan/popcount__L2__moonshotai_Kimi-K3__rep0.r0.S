    .text
    .globl  popcount
    .type   popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
# Masks/constants in r8-r11; rax = current value, rcx = temporary.
# Only caller-saved registers are used.

popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    movq    (%rsi), %rax            # v = a[i]

    # v = v - ((v >> 1) & 0x5555...)        -> 2-bit counts
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  -> 4-bit counts
    movq    %rax, %rcx
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F...        -> 8-bit counts
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # v = (v * 0x0101...) >> 56             -> total in low byte
    imulq   %r11, %rax              # low 64 bits identical for signed/unsigned
    shrq    $56, %rax

    movq    %rax, (%rdx)            # counts[i] = popcount

    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jnz     .Lloop

    ret
    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
