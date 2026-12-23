.section .text
.globl sort8
.type sort8, @function

sort8:
    # Save callee-saved registers we will use (r12-r15)
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n (number of elements), rsi = a (pointer to array)
    movq %rdi, %rcx          # rcx = n
    shrq $3, %rcx            # rcx = n / 8 (number of groups)
    testq %rcx, %rcx
    jz .Ldone                # if n == 0, nothing to do

.Lloop:
    # Load 8 elements (64 bytes) from memory into registers
    movq (%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Sorting network for 8 elements (22 comparators)
    # Each comparator: if (reg_a > reg_b) swap(reg_a, reg_b)
    # Uses %rax as temporary.

    # (0,1)
    movq %r8, %rax
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovg %rax, %r9

    # (2,3)
    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rax, %r11

    # (4,5)
    movq %r12, %rax
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovg %rax, %r13

    # (6,7)
    movq %r14, %rax
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovg %rax, %r15

    # (0,2)
    movq %r8, %rax
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovg %rax, %r10

    # (1,3)
    movq %r9, %rax
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovg %rax, %r11

    # (4,6)
    movq %r12, %rax
    cmpq %r14, %r12
    cmovg %r14, %r12
    cmovg %rax, %r14

    # (5,7)
    movq %r13, %rax
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovg %rax, %r15

    # (1,2)
    movq %r9, %rax
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %rax, %r10

    # (5,6)
    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rax, %r14

    # (0,4)
    movq %r8, %rax
    cmpq %r12, %r8
    cmovg %r12, %r8
    cmovg %rax, %r12

    # (1,5)
    movq %r9, %rax
    cmpq %r13, %r9
    cmovg %r13, %r9
    cmovg %rax, %r13

    # (2,6)
    movq %r10, %rax
    cmpq %r14, %r10
    cmovg %r14, %r10
    cmovg %rax, %r14

    # (3,7)
    movq %r11, %rax
    cmpq %r15, %r11
    cmovg %r15, %r11
    cmovg %rax, %r15

    # (2,4)
    movq %r10, %rax
    cmpq %r12, %r10
    cmovg %r12, %r10
    cmovg %rax, %r12

    # (3,5)
    movq %r11, %rax
    cmpq %r13, %r11
    cmovg %r13, %r11
    cmovg %rax, %r13

    # (1,2)
    movq %r9, %rax
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %rax, %r10

    # (3,4)
    movq %r11, %rax
    cmpq %r12, %r11
    cmovg %r12, %r11
    cmovg %rax, %r12

    # (5,6)
    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rax, %r14

    # (2,3)
    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rax, %r11

    # (4,5)
    movq %r12, %rax
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovg %rax, %r13

    # (3,4)
    movq %r11, %rax
    cmpq %r12, %r11
    cmovg %r12, %r11
    cmovg %rax, %r12

    # Store sorted elements back to memory
    movq %r8, (%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    # Advance to next group of 8
    addq $64, %rsi
    decq %rcx
    jnz .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size sort8, .-sort8
