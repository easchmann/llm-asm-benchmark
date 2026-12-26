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

    # Step 4: v = (v * 0x0101...) >> 56
    # We need the 64-bit low part of (rax * r11), then shift right by 56.
    # mulq %r11 gives rdx:rax = rax * r11 (128-bit), but rdx is the pointer to counts!
    # So we must save rdx before the multiply, or use a different approach.
    # Instead, we can do the multiplication differently:
    # The sum of bytes in rax (which has at most 4-bit values in each byte)
    # can be computed by: (rax * 0x0101010101010101) & 0xFF00000000000000 >> 56
    # But actually, let's use a different method that doesn't destroy rdx.
    # 
    # Alternative: use imul to get the 64-bit low part in a different register.
    # imul %r11, %rax, %rcx  # rcx = (rax * r11) & 0xFFFFFFFFFFFFFFFF
    # But wait, rax currently holds the 8-bit values. Let's restructure.
    #
    # Actually, let's just save and restore rdx around the mul.
    mov %rdx, %r12        # save counts pointer
    mul %r11              # rdx:rax = rax * r11, rdx destroyed
    shr $56, %rax         # rax = top byte of low 64 bits = popcount
    mov %r12, %rdx        # restore counts pointer

    movq %rax, (%rdx)     # store to counts[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
