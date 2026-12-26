.section .text
.globl sort8
.type sort8, @function

sort8:
    # Prologue: save callee-saved registers used for data
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rcx = n / 8 (number of groups)
    movq %rdi, %rcx
    shrq $3, %rcx

.loop:
    # Load 8 elements from memory into registers
    # v[0]..v[7] -> r8..r15
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # 19 compare-swap steps from the sorting network
    # Each step: compare reg_i and reg_j, swap if reg_i > reg_j (signed)

    # Step 0: {0, 1} -> r8, r9
    movq %r8, %rax
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovg %rax, %r9

    # Step 1: {2, 3} -> r10, r11
    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rax, %r11

    # Step 2: {4, 5} -> r12, r13
    movq %r12, %rax
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovg %rax, %r13

    # Step 3: {6, 7} -> r14, r15
    movq %r14, %rax
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovg %rax, %r15

    # Step 4: {0, 2} -> r8, r10
    movq %r8, %rax
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovg %rax, %r10

    # Step 5: {1, 3} -> r9, r11
    movq %r9, %rax
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovg %rax, %r11

    # Step 6: {4, 6} -> r12, r14
    movq %r12, %rax
    cmpq %r14, %r12
    cmovg %r14, %r12
    cmovg %rax, %r14

    # Step 7: {5, 7} -> r13, r15
    movq %r13, %rax
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovg %rax, %r15

    # Step 8: {1, 2} -> r9, r10
    movq %r9, %rax
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %rax, %r10

    # Step 9: {5, 6} -> r13, r14
    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Step 10: {0, 4} -> r8, r12
    movq %r8, %rax
    cmpq %r12, %r8
    cmovg %r12, %r8
    cmovg %rax, %r12

    # Step 11: {3, 7} -> r11, r15
    movq %r11, %rax
    cmpq %r15, %r11
    cmovg %r15, %r11
    cmovg %rax, %r15

    # Step 12: {1, 5} -> r9, r13
    movq %r9, %rax
    cmpq %r13, %r9
    cmovg %r13, %r9
    cmovg %rax, %r13

    # Step 13: {2, 6} -> r10, r14
    movq %r10, %rax
    cmpq %r14, %r10
    cmovg %r14, %r10
    cmovg %rax, %r14

    # Step 14: {1, 4} -> r9, r12
    movq %r9, %rax
    cmpq %r12, %r9
    cmovg %r12, %r9
    cmovg %rax, %r12

    # Step 15: {3, 6} -> r11, r14
    movq %r11, %rax
    cmpq %r14, %r11
    cmovg %r14, %r11
    cmovg %rax, %r14

    # Step 16: {2, 4} -> r10, r12
    movq %r10, %rax
    cmpq %r12, %r10
    cmovg %r12, %r10
    cmovg %rax, %r12

    # Step 17: {3, 5} -> r11, r13
    movq %r11, %rax
    cmpq %r13, %r11
    cmovg %r13, %r11
    cmovg %rax, %r13

    # Step 18: {3, 4} -> r11, r12
    movq %r11, %rax
    cmpq %r12, %r11
    cmovg %r12, %r11
    cmovg %rax, %r12

    # Store sorted 8 elements back to memory
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    # Advance to next group
    addq $64, %rsi
    decq %rcx
    jnz .loop

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size sort8, .-sort8
