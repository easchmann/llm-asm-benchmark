/*
 * popcount - count the number of set bits in each 64-bit element of array a
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V ABI:
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 */

    .globl popcount
    .type popcount, @function

popcount:
    # Save the original n in rdi
    # rdi = remaining count
    # rsi = pointer to current element of a
    # rdx = pointer to current element of counts

    # Load the constants into registers
    mov     $0x5555555555555555, %r8    # mask for 2-bit groups
    mov     $0x3333333333333333, %r9    # mask for 4-bit groups
    mov     $0x0f0f0f0f0f0f0f0f, %r10   # mask for 8-bit groups
    mov     $0x0101010101010101, %r11   # multiplier for summing bytes

    test    %rdi, %rdi
    jle     .Ldone

.Lloop:
    # Load the 64-bit value from a
    mov     (%rsi), %rax

    # Step 1: count bits in 2-bit groups
    # v = v - ((v >> 1) & 0x5555555555555555)
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax

    # Step 2: count bits in 4-bit groups
    # v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rcx
    and     %r9, %rax
    add     %rcx, %rax

    # Step 3: count bits in 8-bit groups
    # v = (v + (v >> 4)) & 0x0f0f0f0f0f0f0f0f
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax

    # Step 4: sum all bytes into the top byte
    # v = (v * 0x0101010101010101) >> 56
    mov     %r11, %rcx
    mul     %rcx
    shr     $56, %rax

    # Store the result (as a 64-bit value) to counts
    mov     %rax, (%rdx)

    # Advance pointers and decrement counter
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
