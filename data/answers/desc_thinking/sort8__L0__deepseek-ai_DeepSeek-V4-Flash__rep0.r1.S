    .text
    .globl sort8
    .type sort8, @function

sort8:
    # System V: rdi = n (count of elements), rsi = a (pointer)
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # r8 = number of 8-element groups
    movq %rdi, %r8
    shrq $3, %r8
    
    # Process each group
    xorl %r9d, %r9d  # group index = 0
    
.Lgroup_loop:
    # r10 = pointer to current group: a + 8*g*8 = a + 64*g
    movq %rsi, %r10
    imulq $64, %r9, %rax
    addq %rax, %r10
    
    # Load 8 elements into registers
    movq 0(%r10), %rax
    movq 8(%r10), %rbx
    movq 16(%r10), %rcx
    movq 24(%r10), %rdx
    movq 32(%r10), %r11
    movq 40(%r10), %r12
    movq 48(%r10), %r13
    movq 56(%r10), %r14
    
    # Sorting network: 19 compare-exchange operations
    # NET[0] = {0,1}
    cmpq %rbx, %rax
    jle 1f
    movq %rax, %r15
    movq %rbx, %rax
    movq %r15, %rbx
1:
    # NET[1] = {2,3}
    cmpq %rdx, %rcx
    jle 2f
    movq %rcx, %r15
    movq %rdx, %rcx
    movq %r15, %rdx
2:
    # NET[2] = {4,5}
    cmpq %r12, %r11
    jle 3f
    movq %r11, %r15
    movq %r12, %r11
    movq %r15, %r12
3:
    # NET[3] = {6,7}
    cmpq %r14, %r13
    jle 4f
    movq %r13, %r15
    movq %r14, %r13
    movq %r15, %r14
4:
    # NET[4] = {0,2}
    cmpq %rcx, %rax
    jle 5f
    movq %rax, %r15
    movq %rcx, %rax
    movq %r15, %rcx
5:
    # NET[5] = {1,3}
    cmpq %rdx, %rbx
    jle 6f
    movq %rbx, %r15
    movq %rdx, %rbx
    movq %r15, %rdx
6:
    # NET[6] = {4,6}
    cmpq %r13, %r11
    jle 7f
    movq %r11, %r15
    movq %r13, %r11
    movq %r15, %r13
7:
    # NET[7] = {5,7}
    cmpq %r14, %r12
    jle 8f
    movq %r12, %r15
    movq %r14, %r12
    movq %r15, %r14
8:
    # NET[8] = {1,2}
    cmpq %rcx, %rbx
    jle 9f
    movq %rbx, %r15
    movq %rcx, %rbx
    movq %r15, %rcx
9:
    # NET[9] = {5,6}
    cmpq %r13, %r12
    jle 10f
    movq %r12, %r15
    movq %r13, %r12
    movq %r15, %r13
10:
    # NET[10] = {0,4}
    cmpq %r11, %rax
    jle 11f
    movq %rax, %r15
    movq %r11, %rax
    movq %r15, %r11
11:
    # NET[11] = {3,7}
    cmpq %r14, %rdx
    jle 12f
    movq %rdx, %r15
    movq %r14, %rdx
    movq %r15, %r14
12:
    # NET[12] = {1,5}
    cmpq %r12, %rbx
    jle 13f
    movq %rbx, %r15
    movq %r12, %rbx
    movq %r15, %r12
13:
    # NET[13] = {2,6}
    cmpq %r13, %rcx
    jle 14f
    movq %rcx, %r15
    movq %r13, %rcx
    movq %r15, %r13
14:
    # NET[14] = {1,4}
    cmpq %r11, %rbx
    jle 15f
    movq %rbx, %r15
    movq %r11, %rbx
    movq %r15, %r11
15:
    # NET[15] = {3,6}
    cmpq %r13, %rdx
    jle 16f
    movq %rdx, %r15
    movq %r13, %rdx
    movq %r15, %r13
16:
    # NET[16] = {2,4}
    cmpq %r11, %rcx
    jle 17f
    movq %rcx, %r15
    movq %r11, %rcx
    movq %r15, %r11
17:
    # NET[17] = {3,5}
    cmpq %r12, %rdx
    jle 18f
    movq %rdx, %r15
    movq %r12, %rdx
    movq %r15, %r12
18:
    # NET[18] = {3,4}
    cmpq %r11, %rdx
    jle 19f
    movq %rdx, %r15
    movq %r11, %rdx
    movq %r15, %r11
19:
    
    # Store results back
    movq %rax, 0(%r10)
    movq %rbx, 8(%r10)
    movq %rcx, 16(%r10)
    movq %rdx, 24(%r10)
    movq %r11, 32(%r10)
    movq %r12, 40(%r10)
    movq %r13, 48(%r10)
    movq %r14, 56(%r10)
    
    # Next group
    incq %r9
    cmpq %r8, %r9
    jl .Lgroup_loop
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size sort8, .-sort8
