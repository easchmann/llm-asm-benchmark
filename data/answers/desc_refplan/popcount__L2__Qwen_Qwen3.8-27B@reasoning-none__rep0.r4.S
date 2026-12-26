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
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & 0x0F0F...
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # Step 4: v = (v * 0x0101010101010101) >> 56
    # Use imul with three-operand form to avoid destroying rdx
    imul %r11, %rax, %rcx   # rcx = (rax * r11) & 0xFFFFFFFFFFFFFFFF
    shr $56, %rcx           # rcx = top byte = popcount

    movq %rcx, (%rdx)     # store to counts[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
