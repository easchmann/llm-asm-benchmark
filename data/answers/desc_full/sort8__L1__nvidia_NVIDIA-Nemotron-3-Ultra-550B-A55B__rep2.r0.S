.globl sort8
.type sort8, @function

.macro SWAP reg1, reg2
    cmp \reg2, \reg1          # compute reg1 - reg2
    mov \reg1, %rax           # save original reg1
    cmovg \reg2, \reg1        # if reg1 > reg2, reg1 = reg2 (smaller)
    cmovg %rax, \reg2         # if reg1 > reg2, reg2 = original reg1 (larger)
.endm

sort8:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rcx            # n (number of elements)
    shr $3, %rcx              # n/8 groups
    test %rcx, %rcx
    jz .Lend

.Lloop:
    # Load 8 elements from memory into registers
    mov (%rsi), %r8
    mov 8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    # Sorting network for 8 elements (19 comparators)
    SWAP %r8, %r9
    SWAP %r10, %r11
    SWAP %r12, %r13
    SWAP %r14, %r15

    SWAP %r8, %r10
    SWAP %r9, %r11
    SWAP %r12, %r14
    SWAP %r13, %r15

    SWAP %r9, %r10
    SWAP %r13, %r14

    SWAP %r8, %r12
    SWAP %r9, %r13
    SWAP %r10, %r14
    SWAP %r11, %r15

    SWAP %r9, %r12
    SWAP %r10, %r13
    SWAP %r11, %r14

    SWAP %r10, %r12
    SWAP %r11, %r13

    SWAP %r11, %r12

    # Store sorted elements back to memory
    mov %r8, (%rsi)
    mov %r9, 8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    add $64, %rsi             # advance to next group (8 * 8 bytes)
    dec %rcx
    jnz .Lloop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
