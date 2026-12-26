.section .text

# Macro for compare-swap (ascending order)
# After: regA <= regB
.macro COMPARE_SWAP regA regB
    cmp \regB, \regA
    cmovg \regA, %rax
    cmovg \regB, \regA
    cmovg %rax, \regB
.endm

.globl sort8
.type sort8, @function
sort8:
    # Arguments: n in %rdi, a in %rsi
    # n is a positive multiple of 8

    # Save callee-saved registers we use: %r12-%r15
    push %r12
    push %r13
    push %r14
    push %r15

    # Compute number of groups = n/8
    mov %rdi, %rcx
    shr $3, %rcx          # %rcx = n/8
    test %rcx, %rcx
    jz .Ldone

    # %rsi is pointer to current group (a)
.Lloop:
    # Load 8 elements into %r8-%r15
    mov (%rsi), %r8
    mov 8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    # Sorting network (19 comparators)
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    COMPARE_SWAP %r8, %r9
    COMPARE_SWAP %r10, %r11
    COMPARE_SWAP %r12, %r13
    COMPARE_SWAP %r14, %r15

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    COMPARE_SWAP %r8, %r10
    COMPARE_SWAP %r9, %r11
    COMPARE_SWAP %r12, %r14
    COMPARE_SWAP %r13, %r15

    # Stage 3: (1,2), (5,6)
    COMPARE_SWAP %r9, %r10
    COMPARE_SWAP %r13, %r14

    # Stage 4: (0,4), (1,5), (2,6), (3,7)
    COMPARE_SWAP %r8, %r12
    COMPARE_SWAP %r9, %r13
    COMPARE_SWAP %r10, %r14
    COMPARE_SWAP %r11, %r15

    # Stage 5: (2,4), (3,5)
    COMPARE_SWAP %r10, %r12
    COMPARE_SWAP %r11, %r13

    # Stage 6: (1,2), (3,4), (5,6)
    COMPARE_SWAP %r9, %r10
    COMPARE_SWAP %r11, %r12
    COMPARE_SWAP %r13, %r14

    # Stage 7: (2,3), (4,5)
    COMPARE_SWAP %r10, %r11
    COMPARE_SWAP %r12, %r13

    # Stage 8: (3,4)
    COMPARE_SWAP %r11, %r12

    # Store sorted elements back
    mov %r8, (%rsi)
    mov %r9, 8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    # Advance to next group
    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
