    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n
    # rsi = a (pointer to unsigned long array)
    # rrdx = counts (pointer to long array)

    # Load the masks into registers
    # r8 = 0x5555555555555555
    # r9 = 0x3333333333333333
    # r10 = 0x0F0F0F0F0F0F0F0F
    # r11 = 0x0101010101010101

    mov     $0x5555555555555555, %r8
    mov     $0x3333333333333333, %r9
    mov     $0x0F0F0F0F0F0F0F0F, %r10
    mov     $0x0101010101010101, %r11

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
    and     %r8, %rcx
    sub     %rcx, %rax

    # Step 2: v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    # 4-bit counts
    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rcx
    and     %r9, %rax
    add     %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    # 8-bit counts
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax

    # Step 4: v = (v * 0x0101010101010101) >> 56
    # The top byte of the 64-bit result is the popcount
    mul     %r11
    shr     $56, %rax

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
