    .globl popcount
    .text
    .p2align 4
popcount:
    # System V x86-64 calling convention:
    # rdi = n
    # rsi = a (unsigned long *)
    # rdx = counts (long *)

    # Save counts pointer since mulq will clobber rdx
    movq %rdx, %r12     # r12 = counts pointer

    # Load constants
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    testq %rdi, %rdi
    je  .done

.loop:
    movq (%rsi), %rax

    # Step 1: v = v - ((v >> 1) & 0x5555...)
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq %rax, %rcx
    andq %r9, %rax
    shrq $2, %rcx
    andq %r9, %rcx
    addq %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & 0x0F0F...
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # Step 4: v = (v * 0x0101...) >> 56
    mulq %r11
    shrq $56, %rax

    # Store result
    movq %rax, (%r12)

    # Advance
    addq $8, %rsi
    addq $8, %r12
    decq %rdi

    testq %rdi, %rdi
    jne .loop

.done:
    ret
