    .globl popcount
    .text
    .p2align 4
popcount:
    # System V x86-64 calling convention:
    # rdi = n
    # rsi = a (unsigned long *)
    # rdx = counts (long *)

    # Load the constants we need for the bit-counting algorithm
    mov $0x5555555555555555, %rcx  # mask for 2-bit groups
    mov $0x3333333333333333, %r8   # mask for 4-bit groups
    mov $0x0F0F0F0F0F0F0F0F, %r9   # mask for 8-bit groups
    mov $0x0101010101010101, %r10  # multiplier for final sum

    testq %rdi, %rdi
    je  .done

.loop:
    # Load the current element
    movq (%rsi), %rax

    # Step 1: v = v - ((v >> 1) & 0x5555555555555555)
    # 2-bit counts
    movq %rax, %r11
    shrq $1, %r11
    andq %rcx, %r11
    subq %r11, %rax

    # Step 2: v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    # 4-bit counts
    movq %rax, %r11
    andq %r8, %rax
    shrq $2, %r11
    andq %r8, %r11
    addq %r11, %rax

    # Step 3: v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    # 8-bit counts
    movq %rax, %r11
    shrq $4, %r11
    addq %r11, %rax
    andq %r9, %rax

    # Step 4: v = (v * 0x0101010101010101) >> 56
    # Sum all 8-bit counts into the top byte
    mulq %r10
    # The result is in rdx:rax (128-bit). We want the top 8 bits of the low 64 bits.
    # Actually, let's think about this. The multiplication of a value where each byte is at most 8
    # by 0x0101010101010101. The sum of the 8 bytes will be in the top byte of the low 64 bits
    # if we do a logical shift right by 56. But we need to be careful: the product might overflow
    # into rdx. However, since each byte is at most 8, and there are 8 bytes, the max sum is 64.
    # 64 * 0x0101010101010101 = 0x4040404040404040, which fits in 64 bits. So rdx will be 0.
    # We want bits 56-63 of rax.
    shrq $56, %rax

    # Store the result
    movq %rax, (%rdx)

    # Advance pointers and decrement counter
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi

    testq %rdi, %rdi
    jne .loop

.done:
    ret
