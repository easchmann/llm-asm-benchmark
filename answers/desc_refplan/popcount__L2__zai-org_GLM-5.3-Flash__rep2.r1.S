# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx.
# Computes the popcount of each 64-bit element of a into counts,
# using the shift-and-subtract/mask method in general-purpose registers.

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    # Load the 64-bit constants once.
    movabs  $0x5555555555555555, %r8       # pairs mask
    movabs  $0x3333333333333333, %r9       # nibble mask
    movabs  $0x0f0f0f0f0f0f0f0f, %r10      # byte mask
    movabs  $0x0101010101010101, %r11      # per-byte multiplier

    testq   %rdi, %rdi
    je      .Ldone

.Lloop:
    movq    (%rsi), %rax                   # v = a[i]

    # v = v - ((v >> 1) & 0x5555...)
    # Each 2-bit field now holds the count of set bits in that field (0..2).
    movq    %rax, %rcx
    shrq    $1, %rcx                       # logical shift: top bit included
    andq    %r8, %rcx
    subq    %rcx, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    # Each 4-bit field now holds the count for that nibble (0..4).
    movq    %rax, %rcx
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F...
    # Each byte now holds the count for that byte (0..8).
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # v = (v * 0x0101...) >> 56
    # The top byte of the product is the sum of all byte counts (0..64).
    imulq   %r11, %rax
    shrq    $56, %rax                      # logical shift

    movq    %rax, (%rdx)                   # counts[i] = popcount(a[i])

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
