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
    pushq %rbx
    
    testq %rdi, %rdi
    jz .Ldone
    
    xorq %r8, %r8              # r8 = group index
    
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
    
    # Bitonic sort network for 8 elements (Batcher's bitonic sort)
    # We sort in ascending order
    
    # Pass 1: depth 3 (compare distance 4)
    cmpq %r14, %r10
    jle .Lp1c0
    xchgq %r10, %r14
.Lp1c0:
    cmpq %r15, %r11
    jle .Lp1c1
    xchgq %r11, %r15
.Lp1c1:
    cmpq %rax, %r12
    jle .Lp1c2
    xchgq %r12, %rax
.Lp1c2:
    cmpq %rcx, %r13
    jle .Lp1c3
    xchgq %r13, %rcx
.Lp1c3:
    
    # Pass 2: depth 2 (compare distance 2)
    cmpq %r12, %r10
    jle .Lp2c0
    xchgq %r10, %r12
.Lp2c0:
    cmpq %r13, %r11
    jle .Lp2c1
    xchgq %r11, %r13
.Lp2c1:
    cmpq %rax, %r14
    jle .Lp2c2
    xchgq %r14, %rax
.Lp2c2:
    cmpq %rcx, %r15
    jle .Lp2c3
    xchgq %r15, %rcx
.Lp2c3:
    
    # Pass 3: depth 2 (compare distance 1)
    cmpq %r11, %r10
    jle .Lp3c0
    xchgq %r10, %r11
.Lp3c0:
    cmpq %r13, %r12
    jle .Lp3c1
    xchgq %r12, %r13
.Lp3c1:
    cmpq %r15, %r14
    jle .Lp3c2
    xchgq %r14, %r15
.Lp3c2:
    cmpq %rcx, %rax
    jle .Lp3c3
    xchgq %rax, %rcx
.Lp3c3:
    
    # Pass 4: depth 1 (compare distance 2)
    cmpq %r12, %r10
    jle .Lp4c0
    xchgq %r10, %r12
.Lp4c0:
    cmpq %r13, %r11
    jle .Lp4c1
    xchgq %r11, %r13
.Lp4c1:
    cmpq %rax, %r14
    jle .Lp4c2
    xchgq %r14, %rax
.Lp4c2:
    cmpq %rcx, %r15
    jle .Lp4c3
    xchgq %r15, %rcx
.Lp4c3:
    
    # Pass 5: depth 1 (compare distance 1)
    cmpq %r11, %r10
    jle .Lp5c0
    xchgq %r10, %r11
.Lp5c0:
    cmpq %r13, %r12
    jle .Lp5c1
    xchgq %r12, %r13
.Lp5c1:
    cmpq %r15, %r14
    jle .Lp5c2
    xchgq %r14, %r15
.Lp5c2:
    cmpq %rcx, %rax
    jle .Lp5c3
    xchgq %rax, %rcx
.Lp5c3:
    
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
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
