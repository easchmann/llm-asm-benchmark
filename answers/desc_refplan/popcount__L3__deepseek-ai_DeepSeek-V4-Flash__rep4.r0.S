.globl popcount
popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    # Save constants in registers (callee-saved not needed; these are caller-saved)

    # Load magic constants
    movabs $0x5555555555555555, %r8   # 0101...01
    movabs $0x3333333333333333, %r9   # 0011...0011
    movabs $0x0F0F0F0F0F0F0F0F, %r10  # 00001111...  (8-bit groups)
    movabs $0x0101010101010101, %r11  # multiplier

.Lloop:
    test %rdi, %rdi
    jz .Ldone

    # Load a[i]
    movq (%rsi), %rax

    # Step 1: v = v - ((v >> 1) & 0x5555...)
    movq %rax, %rcx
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
    imulq %r11, %rax
    shrq $56, %rax

    # Store result
    movq %rax, (%rdx)

    # Advance pointers and decrement counter
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Ldone:
    ret
