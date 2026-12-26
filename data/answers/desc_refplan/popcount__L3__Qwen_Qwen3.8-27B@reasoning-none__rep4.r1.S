    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array)

    # Loop: for each element
    .Lloop:
    test    %rdi, %rdi
    je      .Lend

    # Load the 64-bit value
    mov     (%rsi), %rax

    # Step 1: v = v - ((v >> 1) & 0x5555555555555555)
    # 2-bit counts
    mov     %rax, %rcx
    shr     $1, %rcx
    and     $0x5555555555555555, %rcx
    sub     %rcx, %rax

    # Step 2: v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    # 4-bit counts
    mov     %rax, %rcx
    shr     $2, %rcx
    and     $0x3333333333333333, %rcx
    and     $0x3333333333333333, %rax
    add     %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    # 8-bit counts
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     $0x0F0F0F0F0F0F0F0F, %rax

    # Step 4: v = (v * 0x0101010101010101) >> 56
    # The top byte of the 64-bit result is the popcount
    mov     %rax, %rcx
    mov     $0x0101010101010101, %rax
    mul     %rcx
    # Result is in rdx:eax (128 bits), but we only need the low 64 bits
    # Actually, mul r64,r64 gives a 128-bit result in rdx:rax
    # We want the high 8 bits of the low 64-bit product
    # Wait, let me reconsider the multiplication approach

    # Actually, let's use a simpler approach for the final summation
    # Sum the 8 bytes in rax
    # rax has 8 bytes, each containing a count (0-8)
    # We can sum them using shifts and adds

    # Clear the upper bytes and sum
    mov     %rax, %rcx
    shr     $8, %rcx
    add     %rcx, %rax
    mov     %rax, %rcx
    shr     $16, %rcx
    add     %rcx, %rax
    mov     %rax, %rcx
    shr     $32, %rcx
    add     %rcx, %rax
    and     $0xFF, %rax

    # Store the result
    mov     %rax, (%rdx)

    # Advance pointers
    add     $8, %rsi
    add     $8, %rdx

    # Decrement count
    dec     %rdi

    jmp     .Lloop

    .Lend:
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack, "", @progbits
