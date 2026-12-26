.globl sort8
.text
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    testq %rdi, %rdi
    jz .Ldone
    
    xorq %r8, %r8              # r8 = group index (0, 1, 2, ...)
    
.Lgroup_loop:
    cmpq %rdi, %r8
    jge .Ldone
    
    # r9 = pointer to current group of 8 elements
    leaq (%rsi,%r8,8), %r9
    
    # Load 8 longs into registers
    movq 0(%r9), %r10
    movq 8(%r9), %r11
    movq 16(%r9), %r12
    movq 24(%r9), %r13
    movq 32(%r9), %r14
    movq 40(%r9), %r15
    movq 48(%r9), %rax
    movq 56(%r9), %rcx
    
    # Bitonic sort network for 8 elements
    # Stage 1: Compare (0,1), (2,3), (4,5), (6,7)
    cmpq %r11, %r10
    jle .L1_0
    xchgq %r10, %r11
.L1_0:
    cmpq %r13, %r12
    jle .L1_1
    xchgq %r12, %r13
.L1_1:
    cmpq %r15, %r14
    jle .L1_2
    xchgq %r14, %r15
.L1_2:
    cmpq %rcx, %rax
    jle .L1_3
    xchgq %rax, %rcx
.L1_3:
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmpq %r12, %r10
    jle .L2_0
    xchgq %r10, %r12
.L2_0:
    cmpq %r13, %r11
    jle .L2_1
    xchgq %r11, %r13
.L2_1:
    cmpq %r15, %r14
    jle .L2_2
    xchgq %r14, %r15
.L2_2:
    cmpq %rcx, %rax
    jle .L2_3
    xchgq %rax, %rcx
.L2_3:
    
    # Stage 3: Compare (0,1), (2,3), (4,5), (6,7)
    cmpq %r11, %r10
    jle .L3_0
    xchgq %r10, %r11
.L3_0:
    cmpq %r13, %r12
    jle .L3_1
    xchgq %r12, %r13
.L3_1:
    cmpq %r15, %r14
    jle .L3_2
    xchgq %r14, %r15
.L3_2:
    cmpq %rcx, %rax
    jle .L3_3
    xchgq %rax, %rcx
.L3_3:
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    cmpq %r14, %r10
    jle .L4_0
    xchgq %r10, %r14
.L4_0:
    cmpq %r15, %r11
    jle .L4_1
    xchgq %r11, %r15
.L4_1:
    cmpq %rax, %r12
    jle .L4_2
    xchgq %r12, %rax
.L4_2:
    cmpq %rcx, %r13
    jle .L4_3
    xchgq %r13, %rcx
.L4_3:
    
    # Stage 5: Compare (0,2), (1,3), (4,6), (5,7)
    cmpq %r12, %r10
    jle .L5_0
    xchgq %r10, %r12
.L5_0:
    cmpq %r13, %r11
    jle .L5_1
    xchgq %r11, %r13
.L5_1:
    cmpq %rax, %r14
    jle .L5_2
    xchgq %r14, %rax
.L5_2:
    cmpq %rcx, %r15
    jle .L5_3
    xchgq %r15, %rcx
.L5_3:
    
    # Stage 6: Compare (0,1), (2,3), (4,5), (6,7)
    cmpq %r11, %r10
    jle .L6_0
    xchgq %r10, %r11
.L6_0:
    cmpq %r13, %r12
    jle .L6_1
    xchgq %r12, %r13
.L6_1:
    cmpq %r15, %r14
    jle .L6_2
    xchgq %r14, %r15
.L6_2:
    cmpq %rcx, %rax
    jle .L6_3
    xchgq %rax, %rcx
.L6_3:
    
    # Store sorted values back
    movq %r10, 0(%r9)
    movq %r11, 8(%r9)
    movq %r12, 16(%r9)
    movq %r13, 24(%r9)
    movq %r14, 32(%r9)
    movq %r15, 40(%r9)
    movq %rax, 48(%r9)
    movq %rcx, 56(%r9)
    
    # Move to next group
    addq $8, %r8
    jmp .Lgroup_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
