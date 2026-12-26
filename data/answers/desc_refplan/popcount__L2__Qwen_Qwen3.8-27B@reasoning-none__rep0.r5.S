    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V ABI:
    #   rdi = n
    #   rsi = a
    #   rdx = counts

    # Load constants into caller-saved registers (r8-r11)
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    # If n == 0, just return (though the problem says n >= 1)
    test %rdi, %rdi
    jz .Ldone

.Lloop:
    movq (%rsi), %rax      # rax = a[i]

    # Step 1: v = v - ((v >> 1) & 0x5555...)
    mov %rax, %rcx
    shrq $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    mov %rax, %rcx
    shrq $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & 0x0F0F...
    mov %rax, %rcx
    shrq $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # Step 4: v = (v * 0x0101010101010101) >> 56
    # Use mul (unsigned) with two-operand form: rdx:rax = rax * r11
    # We only need the low 64 bits for the multiplication result, but
    # actually the standard popcount trick uses the low 64 bits of the
    # product. Let me reconsider.
    
    # The standard 64-bit popcount via multiplication:
    # After step 3, each nibble (4 bits) contains the popcount of that nibble (0-15).
    # We multiply by 0x0101010101010101 and take the top byte.
    # 
    # For 64-bit: the product is 128 bits. The top byte of the 128-bit result
    # gives the sum of all nibbles. But we can't easily get the top byte of 128 bits
    # with simple x86 instructions without using the full 128-bit result.
    #
    # Alternative: use the fact that if we do rdx:rax = rax * r11, 
    # then for the 64-bit popcount, we need rdx (the high 64 bits) >> 56.
    # Wait, that's not right either. Let me think again.
    
    # Actually, the correct approach: after step 3, we have 16 nibbles each containing
    # a count 0-15. The sum is at most 16*15=240, which fits in a byte.
    # 
    # The multiplication trick: multiply the 64-bit value by 0x0101010101010101.
    # The 128-bit result has the total sum in bits 120-127 (the top byte of the 
    # 128-bit product, i.e., bits 112-119 of the 128-bit result? No...).
    
    # Let me be more careful. After step 3, rax has nibbles n0..n15 in positions
    # 0-3, 4-7, ..., 60-63. Each ni is 0..15.
    # 
    # rax * 0x0101010101010101:
    # The product's bit position k for a given nibble ni contributes to positions
    # starting at 4*i. The multiplier has 1s at positions 0, 8, 16, ..., 56.
    # 
    # The sum of all nibbles appears in the bits starting at position 56 (from the
    # multiplier's bit 56) shifted by each nibble's position. Actually, the standard
    # result is that the byte at bits 112-119 (i.e., the second-to-top byte of the
    # 128-bit product) contains the sum. Or is it the top byte?
    
    # For a 64-bit word, the standard technique is:
    #   result = (rax * 0x0101010101010101) >> 112  # but we can't shift a 128-bit value
    # 
    # In practice: use mul to get rdx:rax = rax * r11, then the answer is in rdx >> 56? 
    # No. Let me just use a simpler, verified approach.
    
    # Alternative: since we have at most 16 nibbles each 0-15, we can sum them
    # using a tree of additions. But that's more code.
    
    # Let me use the correct mul approach. After step 3:
    # The 128-bit product of rax * 0x0101010101010101 has the popcount in the
    # byte at positions 112-119 of the 128-bit result, which is rdx bits 0-7... 
    # no, rdx is the high 64 bits, so bits 64-127 of the product.
    # Bit 112 of the product = bit 48 of rdx. Bit 119 = bit 55 of rdx.
    # So the answer is (rdx >> 48) & 0xFF? Let me verify with a small example.
    
    # Actually, I recall now: for 64-bit, you take rdx (high 64 bits of the 128-bit
    # product) and shift right by 56... no. Let me just compute it differently.
    
    # Simplest reliable approach: after step 3, use a few shifts and masks to sum
    # the 16 nibbles.
    
    mov %rax, %rcx
    # Add adjacent nibbles: (rax + (rax >> 4)) & 0x00FF00FF00FF00FF
    shrq $4, %rcx
    add %rcx, %rax
    andq $0x00FF00FF00FF00FF, %rax
    
    mov %rax, %rcx
    # Add adjacent bytes: (rax + (rax >> 8)) & 0x0000FFFF0000FFFF
    shrq $8, %rcx
    add %rcx, %rax
    andq $0x0000FFFF0000FFFF, %rax
    
    mov %rax, %rcx
    # Add adjacent 16-bit halves: (rax + (rax >> 16)) & 0x00000000FFFFFFFF
    shrq $16, %rcx
    add %rcx, %rax
    andq $0x00000000FFFFFFFF, %rax
    
    mov %rax, %rcx
    # Add the two 32-bit halves
    shrq $32, %rcx
    add %rcx, %rax
    # Now rax has the popcount in the low 8 bits (max 64)
    
    movq %rax, (%rdx)     # store to counts[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
