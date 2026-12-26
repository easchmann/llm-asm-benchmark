.globl sort8
.text

sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # rdi = n, rsi = a
    movq %rsi, %rbx          # rbx = a
    movq %rdi, %r12           # r12 = n
    shrq $3, %r12             # r12 = n/8 (group count)
    movq %r12, %r13           # r13 = n_group

    # If n_group == 0, skip
    testq %r13, %r13
    jz .L_done

    # Main loop
    xorl %r14d, %r14d         # r14 = 0 (group index)
    movq %rbx, %rax           # rax = current group base

.L_group_loop:
    # Load 8 longs into scalar registers
    movq (%rax), %r8
    movq 8(%rax), %r9
    movq 16(%rax), %r10
    movq 24(%rax), %r11
    movq 32(%rax), %rdx
    movq 40(%rax), %rcx
    movq 48(%rax), %rsi
    movq 56(%rax), %rdi

    # Sorting network for 8 elements - correct sequence
    # Step 1: Compare-Exchange (0,1), (2,3), (4,5), (6,7)
    cmpq %r9, %r8
    jle 1f
    xchgq %r8, %r9
1:
    cmpq %r11, %r10
    jle 2f
    xchgq %r10, %r11
2:
    cmpq %rcx, %rdx
    jle 3f
    xchgq %rdx, %rcx
3:
    cmpq %rdi, %rsi
    jle 4f
    xchgq %rsi, %rdi
4:
    # Step 2: (0,2), (1,3), (4,6), (5,7)
    cmpq %r10, %r8
    jle 5f
    xchgq %r8, %r10
5:
    cmpq %r11, %r9
    jle 6f
    xchgq %r9, %r11
6:
    cmpq %rsi, %rdx
    jle 7f
    xchgq %rdx, %rsi
7:
    cmpq %rdi, %rcx
    jle 8f
    xchgq %rcx, %rdi
8:
    # Step 3: (0,4), (1,5), (2,6), (3,7)
    cmpq %rdx, %r8
    jle 9f
    xchgq %r8, %rdx
9:
    cmpq %rcx, %r9
    jle 10f
    xchgq %r9, %rcx
10:
    cmpq %rsi, %r10
    jle 11f
    xchgq %r10, %rsi
11:
    cmpq %rdi, %r11
    jle 12f
    xchgq %r11, %rdi
12:
    # Step 4: (1,2), (3,4), (5,6)
    cmpq %r10, %r9
    jle 13f
    xchgq %r9, %r10
13:
    cmpq %rdx, %r11
    jle 14f
    xchgq %r11, %rdx
14:
    cmpq %rsi, %rcx
    jle 15f
    xchgq %rcx, %rsi
15:
    # Step 5: (2,3), (4,5)
    cmpq %r11, %r10
    jle 16f
    xchgq %r10, %r11
16:
    cmpq %rcx, %rdx
    jle 17f
    xchgq %rdx, %rcx
17:
    # Step 6: (3,4)
    cmpq %rdx, %r11
    jle 18f
    xchgq %r11, %rdx
18:

    # Store sorted values back
    movq %r8, (%rax)
    movq %r9, 8(%rax)
    movq %r10, 16(%rax)
    movq %r11, 24(%rax)
    movq %rdx, 32(%rax)
    movq %rcx, 40(%rax)
    movq %rsi, 48(%rax)
    movq %rdi, 56(%rax)

    # Advance pointer to next group
    addq $64, %rax

    # Increment group counter
    incq %r14
    cmpq %r13, %r14
    jl .L_group_loop

.L_done:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
