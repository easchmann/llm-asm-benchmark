.globl sort8
.type sort8, @function

sort8:
    push %rbp
    mov %rsp, %rbp
    # Save callee-saved registers we will use
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = n, rsi = a
    # number of 8-element blocks
    mov %rdi, %rcx
    shr $3, %rcx
    test %rcx, %rcx
    jz .Ldone

.Lloop:
    # Load 8 longs from (*rsi) into r8..r15
    mov 0(%rsi),  %r8
    mov 8(%rsi),  %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    # Sorting network: 19 comparators
    # (0,1)
    mov %r8, %rdx
    cmp %r9, %r8
    cmovg %r9, %r8
    cmovg %rdx, %r9
    # (2,3)
    mov %r10, %rdx
    cmp %r11, %r10
    cmovg %r11, %r10
    cmovg %rdx, %r11
    # (4,5)
    mov %r12, %rdx
    cmp %r13, %r12
    cmovg %r13, %r12
    cmovg %rdx, %r13
    # (6,7)
    mov %r14, %rdx
    cmp %r15, %r14
    cmovg %r15, %r14
    cmovg %rdx, %r15

    # (0,2)
    mov %r8, %rdx
    cmp %r10, %r8
    cmovg %r10, %r8
    cmovg %rdx, %r10
    # (1,3)
    mov %r9, %rdx
    cmp %r11, %r9
    cmovg %r11, %r9
    cmovg %rdx, %r11
    # (4,6)
    mov %r12, %rdx
    cmp %r14, %r12
    cmovg %r14, %r12
    cmovg %rdx, %r14
    # (5,7)
    mov %r13, %rdx
    cmp %r15, %r13
    cmovg %r15, %r13
    cmovg %rdx, %r15

    # (1,2)
    mov %r9, %rdx
    cmp %r10, %r9
    cmovg %r10, %r9
    cmovg %rdx, %r10
    # (5,6)
    mov %r13, %rdx
    cmp %r14, %r13
    cmovg %r14, %r13
    cmovg %rdx, %r14

    # (0,4)
    mov %r8, %rdx
    cmp %r12, %r8
    cmovg %r12, %r8
    cmovg %rdx, %r12
    # (1,5)
    mov %r9, %rdx
    cmp %r13, %r9
    cmovg %r13, %r9
    cmovg %rdx, %r13
    # (2,6)
    mov %r10, %rdx
    cmp %r14, %r10
    cmovg %r14, %r10
    cmovg %rdx, %r14
    # (3,7)
    mov %r11, %rdx
    cmp %r15, %r11
    cmovg %r15, %r11
    cmovg %rdx, %r15

    # (2,4)
    mov %r10, %rdx
    cmp %r12, %r10
    cmovg %r12, %r10
    cmovg %rdx, %r12
    # (3,5)
    mov %r11, %rdx
    cmp %r13, %r11
    cmovg %r13, %r11
    cmovg %rdx, %r13

    # (1,2) again
    mov %r9, %rdx
    cmp %r10, %r9
    cmovg %r10, %r9
    cmovg %rdx, %r10
    # (3,4)
    mov %r11, %rdx
    cmp %r12, %r11
    cmovg %r12, %r11
    cmovg %rdx, %r12
    # (5,6) again
    mov %r13, %rdx
    cmp %r14, %r13
    cmovg %r14, %r13
    cmovg %rdx, %r14

    # Store sorted block back
    mov %r8,  0(%rsi)
    mov %r9,  8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    # Advance pointer and loop
    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
