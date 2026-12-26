/*
 * popcount - count set bits in each element of a
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Load the magic constants into r8, r9, r10, r11
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    # Check if n == 0
    testq %rdi, %rdi
    jz 1f

.Lloop:
    # Load the current element
    movq (%rsi), %rax

    # Step 1: count pairs of bits
    # v = v - ((v >> 1) & mask1)
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # Step 2: count 4-bit groups
    # v = (v & mask2) + ((v >> 2) & mask2)
    movq %rax, %rcx
    andq %r9, %rcx
    movq %rax, %rax
    shrq $2, %rax
    andq %r9, %rax
    addq %rcx, %rax

    # Step 3: count 8-bit groups
    # v = (v + (v >> 4)) & mask3
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # Step 4: sum all bytes using multiply
    # v = (v * mult) >> 56
    imulq %r11, %rax
    shrq $56, %rax

    # Store the result
    movq %rax, (%rdx)

    # Advance pointers and decrement counter
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop

1:
    ret
    .size popcount, .-popcount
