    .text
    .globl  popcount
    .type   popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n (>= 1), rsi = a, rdx = counts
# SWAR bit count (POPCNT is not part of SSE2/AVX/AVX2).

popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11
.Lloop:
    movq    (%rsi), %rax            # v = a[i]

    movq    %rax, %rcx              # v -= (v >> 1) & 0x5555...
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    movq    %rax, %rcx              # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    shrq    $2, %rcx
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rcx, %rax

    movq    %rax, %rcx              # v = (v + (v >> 4)) & 0x0F0F...
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    imulq   %r11, %rax              # v = (v * 0x0101...) >> 56
    shrq    $56, %rax

    movq    %rax, (%rdx)            # counts[i] = v
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
    ret
    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
