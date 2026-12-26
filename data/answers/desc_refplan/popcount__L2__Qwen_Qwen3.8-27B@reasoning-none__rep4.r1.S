    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n
    # rsi = a
    # rdx = counts

    # Load constants into r8, r9, r10, r11
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    # Loop: while n > 0
.L_loop:
    # rax = *a[i]
    movq (%rsi), %rax

    # v = v - ((v >> 1) & mask1)  -- 2-bit counts
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # v = (v & mask2) + ((v >> 2) & mask2)  -- 4-bit counts
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax

    # v = (v + (v >> 4)) & mask3  -- 8-bit counts
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # v = (v * 0x0101010101010101) >> 56  -- sum of bytes
    # We need to compute the 64-bit product and take the top byte.
    # mulq gives 128-bit result in rdx:rax
    # But we only want the top byte of the low 64 bits (rax)
    # Actually, the standard method: multiply by 0x0101... and shift right by 56
    # The low 64 bits of the product contain the sum in the top byte
    # However, mulq destroys rdx. We need to be careful.
    
    # Save the value we want to multiply
    movq %rax, %rcx
    
    # Multiply: rdx:rax = rcx * r11
    mulq %r11
    
    # The sum of the 8 bytes is in the top byte of rax (bits 56-63)
    shrq $56, %rax

    # Store count
    movq %rax, (%rdx)

    # Advance pointers
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .L_loop

    ret
    .size popcount, .-popcount
