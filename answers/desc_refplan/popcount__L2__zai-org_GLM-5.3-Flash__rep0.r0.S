# void popcount(long n, const unsigned long *a, long *counts)
# Computes counts[i] = popcount(a[i]) for 0 <= i < n.
# System V AMD64: n in rdi, a in rsi, counts in rdx.

    .text
    .globl popcount
popcount:
    # rdi = n (remaining element count)
    # rsi = pointer into a, advance by 8 per element
    # rdx = pointer into counts, advance by 8 per element

    movabsq $0x5555555555555555, %r8    # mask for 2-bit fields
    movabsq $0x3333333333333333, %r9    # mask for 4-bit fields
    movabsq $0x0F0F0F0F0F0F0F0F, %r10   # mask for 8-bit fields
    movabsq $0x0101010101010101, %r11   # multiplier for horizontal sum

.Lloop:
    testq %rdi, %rdi
    jle .Ldone

    movq (%rsi), %rax           # v = a[i]

    # 2-bit counts: v = v - ((v >> 1) & 0x5555...)
    movq %rax, %rcx
    shrq $1, %rcx               # logical shift: top bit must be counted
    andq %r8, %rcx
    subq %rcx, %rax

    # 4-bit counts: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rax
    andq %r9, %rcx
    addq %rcx, %rax

    # 8-bit counts: v = (v + (v >> 4)) & 0x0F0F...
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # Sum all 8 bytes: v = (v * 0x0101...) >> 56
    imulq %r11, %rax
    shrq $56, %rax              # logical shift; result is in [0, 64]

    movq %rax, (%rdx)           # counts[i] = popcount

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Ldone:
    ret
