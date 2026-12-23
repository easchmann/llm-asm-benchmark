# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx.
# Computes popcount of each 64-bit element of a into counts[i],
# using the parallel shift-and-subtract/mask bit-count method in
# general-purpose registers (no AVX-512, no external calls).

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    # Load 64-bit masks once.
    movabsq $0x5555555555555555, %r8    # 01-bit mask
    movabsq $0x3333333333333333, %r9    # 02-bit mask
    movabsq $0x0F0F0F0F0F0F0F0F, %r10   # 04-bit mask
    movabsq $0x0101010101010101, %r11   # multiplier for byte sums

.Lloop:
    test %rdi, %rdi
    jle .Ldone

    mov (%rsi), %rax                    # v = a[i]

    # Step 1: 2-bit fields hold count of bits in each 2-bit group.
    # v = v - ((v >> 1) & 0x5555...)   (logical shift; counts bit 63 too)
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # Step 2: 4-bit fields hold count of bits in each 4-bit group.
    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rax
    and %r9, %rcx
    add %rcx, %rax

    # Step 3: 8-bit fields hold count of bits in each byte.
    # v = (v + (v >> 4)) & 0x0F0F...
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # Step 4: sum the 8 byte-counts into the top byte.
    # v = (v * 0x0101...) >> 56
    imulq %r11, %rax
    shr $56, %rax                       # logical shift; result 0..64

    mov %rax, (%rdx)                    # counts[i] = c

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jmp .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
