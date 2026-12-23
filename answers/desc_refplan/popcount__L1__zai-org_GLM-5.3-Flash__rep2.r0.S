# popcount(long n, const unsigned long *a, long *counts)
# System V x86-64: n -> rdi, a -> rsi, counts -> rdx
# Computes, for each i: counts[i] = popcount(a[i]) using SWAR bit tricks.

    .text
    .globl popcount
    .type popcount, @function
popcount:
    # Load constant masks once.
    movabsq $0x5555555555555555, %r8    # 01/01 pairs mask
    movabsq $0x3333333333333333, %r9    # 0011 nibble mask
    movabsq $0x0F0F0F0F0F0F0F0F, %r10   # 00001111 byte mask
    movabsq $0x0101010101010101, %r11   # byte-sum multiplier

.Lloop:
    testq %rdi, %rdi
    je .Ldone

    movq  (%rsi), %rax                  # v = a[i]

    # 2-bit field counts: v = v - ((v >> 1) & 0x5555...)
    movq  %rax, %rcx
    shrq  $1, %rcx                      # logical shift: top bit handled too
    andq  %r8, %rcx
    subq  %rcx, %rax

    # 4-bit field counts: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq  %rax, %rcx
    andq  %r9, %rax
    shrq  $2, %rcx
    andq  %r9, %rcx
    addq  %rcx, %rax

    # 8-bit field counts: v = (v + (v >> 4)) & 0x0F0F...
    movq  %rax, %rcx
    shrq  $4, %rcx
    addq  %rcx, %rax
    andq  %r10, %rax

    # Full byte sums: v = (v * 0x0101...) >> 56
    imulq %r11, %rax                    # keep low 64 bits
    shrq  $56, %rax                     # high byte = total popcount (0..64)

    movq  %rax, (%rdx)

    addq  $8, %rsi
    addq  $8, %rdx
    decq  %rdi
    jmp   .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
