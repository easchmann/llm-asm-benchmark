    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Arguments:
    #   rdi = n
    #   rsi = a (unsigned long *)
    #   rdx = counts (long *)

    # Check if n is 0
    testq $0, %rdi
    jz .Ldone

    # Load masks into registers
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    # Load current element
    movq (%rsi), %rax
    movq %rax, %rcx

    # Step 1: v = v - ((v >> 1) & 0x5555...)
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & 0x0F0F...
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # Step 4: v = (v * 0x0101...) >> 56
    # mulq multiplies rax by r11, storing result in rdx:rax
    mulq %r11
    # The count is in the top byte of rax (bits 56-63)
    shrq $56, %rax

    # Store result
    movq %rax, (%rdx)

    # Advance pointers and decrement counter
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
