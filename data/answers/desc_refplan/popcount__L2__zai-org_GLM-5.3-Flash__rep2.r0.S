# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx.
# Computes the popcount of each 64-bit element of a into counts,
# using the shift-and-subtract/mask method in general-purpose registers.

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    # Load the 64-bit constants once.
    movabs  r8,  0x5555555555555555      # pairs mask
    movabs  r9,  0x3333333333333333      # nibble mask
    movabs  r10, 0x0F0F0F0F0F0F0F0F      # byte mask
    movabs  r11, 0x0101010101010101      # per-byte multiplier

    test    rdi, rdi
    je      .Ldone

.Lloop:
    mov     rax, [rsi]                   # v = a[i]

    # v = v - ((v >> 1) & 0x5555...)
    # Each 2-bit field now holds the count of set bits in that field (0..2).
    mov     rcx, rax
    shr     rcx, 1                       # logical shift: top bit included
    and     rcx, r8
    sub     rax, rcx

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    # Each 4-bit field now holds the count for that nibble (0..4).
    mov     rcx, rax
    and     rax, r9
    shr     rcx, 2
    and     rcx, r9
    add     rax, rcx

    # v = (v + (v >> 4)) & 0x0F0F...
    # Each byte now holds the count for that byte (0..8).
    mov     rcx, rax
    shr     rcx, 4
    add     rax, rcx
    and     rax, r10

    # v = (v * 0x0101...) >> 56
    # The top byte of the product is the sum of all byte counts (0..64).
    imul    rax, r11
    shr     rax, 56                      # logical shift

    mov     [rdx], rax                   # counts[i] = popcount(a[i])

    add     rsi, 8
    add     rdx, 8
    dec     rdi
    jne     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
