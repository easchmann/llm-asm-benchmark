.section .text
.global sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    # n is multiple of 8
    # r12-r15, rbx, rbp are callee-saved and must be preserved
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx         # rcx = n
    shrq $3, %rcx           # rcx = n/8 (number of groups)
    testq %rcx, %rcx
    jz .Lend

.Louter:
    # Load 8 longs from memory into registers
    # Use callee-saved registers for indices 2,3,4,5
    movq (%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r12
    movq 24(%rsi), %r13
    movq 32(%rsi), %r14
    movq 40(%rsi), %r15
    movq 48(%rsi), %rax
    movq 56(%rsi), %rdx

    # NET = {
    # {0,1}, {2,3}, {4,5}, {6,7}, {0,2}, {1,3}, {4,6}, {5,7},
    # {1,2}, {5,6}, {0,4}, {3,7}, {1,5}, {2,6}, {1,4}, {3,6},
    # {2,4}, {3,5}, {3,4}
    # }
    # Indices: 0:r8, 1:r9, 2:r12, 3:r13, 4:r14, 5:r15, 6:rax, 7:rdx

    # Step 0: {0,1} -> r8, r9
    cmpq %r9, %r8
    jle .L0
    xchgq %r9, %r8
.L0:
    # Step 1: {2,3} -> r12, r13
    cmpq %r13, %r12
    jle .L1
    xchgq %r13, %r12
.L1:
    # Step 2: {4,5} -> r14, r15
    cmpq %r15, %r14
    jle .L2
    xchgq %r15, %r14
.L2:
    # Step 3: {6,7} -> rax, rdx
    cmpq %rdx, %rax
    jle .L3
    xchgq %rdx, %rax
.L3:
    # Step 4: {0,2} -> r8, r12
    cmpq %r12, %r8
    jle .L4
    xchgq %r12, %r8
.L4:
    # Step 5: {1,3} -> r9, r13
    cmpq %r13, %r9
    jle .L5
    xchgq %r13, %r9
.L5:
    # Step 6: {4,6} -> r14, rax
    cmpq %rax, %r14
    jle .L6
    xchgq %rax, %r14
.L6:
    # Step 7: {5,7} -> r15, rdx
    cmpq %rdx, %r15
    jle .L7
    xchgq %rdx, %r15
.L7:
    # Step 8: {1,2} -> r9, r12
    cmpq %r12, %r9
    jle .L8
    xchgq %r12, %r9
.L8:
    # Step 9: {5,6} -> r15, rax
    cmpq %rax, %r15
    jle .L9
    xchgq %rax, %r15
.L9:
    # Step 10: {0,4} -> r8, r14
    cmpq %r14, %r8
    jle .L10
    xchgq %r14, %r8
.L10:
    # Step 11: {3,7} -> r13, rdx
    cmpq %rdx, %r13
    jle .L11
    xchgq %rdx, %r13
.L11:
    # Step 12: {1,5} -> r9, r15
    cmpq %r15, %r9
    jle .L12
    xchgq %r15, %r9
.L12:
    # Step 13: {2,6} -> r12, rax
    cmpq %rax, %r12
    jle .L13
    xchgq %rax, %r12
.L13:
    # Step 14: {1,4} -> r9, r14
    cmpq %r14, %r9
    jle .L14
    xchgq %r14, %r9
.L14:
    # Step 15: {3,6} -> r13, rax
    cmpq %rax, %r13
    jle .L15
    xchgq %rax, %r13
.L15:
    # Step 16: {2,4} -> r12, r14
    cmpq %r14, %r12
    jle .L16
    xchgq %r14, %r12
.L16:
    # Step 17: {3,5} -> r13, r15
    cmpq %r15, %r13
    jle .L17
    xchgq %r15, %r13
.L17:
    # Step 18: {3,4} -> r13, r14
    cmpq %r14, %r13
    jle .L18
    xchgq %r14, %r13
.L18:

    # Store back 8 sorted elements
    movq %r8, (%rsi)
    movq %r9, 8(%rsi)
    movq %r12, 16(%rsi)
    movq %r13, 24(%rsi)
    movq %r14, 32(%rsi)
    movq %r15, 40(%rsi)
    movq %rax, 48(%rsi)
    movq %rdx, 56(%rsi)

    # Advance to next group
    addq $64, %rsi        # 8 * 8 bytes
    decq %rcx
    jnz .Louter

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size sort8, .-sort8
