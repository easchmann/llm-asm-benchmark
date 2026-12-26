    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V ABI:
    #   rdi = n
    #   rsi = a
    #   rdx = counts

    # Load constants into callee-saved... wait, the plan says caller-saved.
    # Actually, r8-r11 are caller-saved in System V AMD64 ABI.
    # So we can use them freely without saving.

    # We need these masks:
    # r8: 0x5555555555555555
    # r9: 0x3333333333333333
    # r10: 0x0F0F0F0F0F0F0F0F
    # r11: 0x0101010101010101

    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    test %rdi, %rdi
    jz 1f

2:
    movq (%rsi), %rax      # rax = a[i]

    # Step 1: v = v - ((v >> 1) & mask55)
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # Step 2: v = (v & mask33) + ((v >> 2) & mask33)
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & mask0F
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # Step 4: v = (v * 0x0101...) >> 56
    mov %rax, %rcx
    mov %rax, %rax        # rax still holds v
    mul %r11              # rdx:rax = rax * r11
    shr $56, %rdx         # we want the top byte of the low 64 bits? 
    # Wait: v * 0x0101... gives us the sum in the top byte of the 64-bit product.
    # The product is 128 bits. We want the high byte of the low 64 bits? 
    # Actually, for popcount using multiply: after step 3, each byte has the count (0-8).
    # Multiplying by 0x0101010101010101 accumulates all bytes into the top byte.
    # The result in the top byte (bits 56-63) of the low 64 bits is the total count.
    # So we take rdx (high 64 bits of mul) and shift right by 56? No.
    # Actually, mul gives rdx:rax. The count is in the top byte of rax (bits 56-63).
    # Let me reconsider: after step 3, rax has bytes b0..b7 each holding 0-8.
    # rax * 0x0101010101010101: the sum of all bytes ends up in the top byte of the low 64-bit result.
    # So we need (rax * mask) >> 56, keeping the low 64 bits of the product.
    # rax * r11 -> rdx:rax. The low 64 bits are in rax. Top byte of rax is bits 56-63.
    # So: mov %rax, %rcx; mul %r11; then the answer is in rdx? No.
    # Let me use: mov %rax, %rcx; mul %r11; mov %rdx, %rax? No.
    # The product is 128 bits: rdx:rax. The sum is in the top byte of the low 64 bits, i.e., rax[56:63].
    # So: mov %rax, %rcx; mul %r11; shr $56, %rax  -- but this destroys rax. We store to counts.
    # Actually, let's just do: mov %rax, %rcx; mul %r11; movb $0, ... no.
    # The value we want is (low64_product >> 56). That's in rax[56:63].
    # So after mul, rax holds the low 64 bits. We do:
    #   mov %rax, %rcx
    #   mul %r11  -> rdx:rax
    #   Now rax has the low 64 bits. We want rax >> 56.
    #   But rax >> 56 gives us a value 0-255. That's our count.
    #   We store that to counts[i].
    
    # Redo step 4 properly:
    mov %rax, %rcx
    mul %r11              # rdx:rax = rax * r11, rax = low 64 bits
    shr $56, %rax         # rax = top byte of low 64 bits = popcount

    movq %rax, (%rdx)     # store to counts[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz 2b

1:
    ret
    .size popcount, .-popcount
