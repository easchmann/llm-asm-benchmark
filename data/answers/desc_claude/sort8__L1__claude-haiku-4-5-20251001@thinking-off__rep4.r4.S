.globl sort8

sort8:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    mov %rdi, %rax
    shr $3, %rax        # rax = number of groups (n / 8)
    test %rax, %rax
    jz .Ldone
    
    xor %rcx, %rcx      # rcx = group counter
    
.Lgroup_loop:
    cmp %rax, %rcx
    jge .Ldone
    
    # Calculate offset: rcx * 8 * 8 = rcx * 64
    mov %rcx, %r8
    shl $6, %r8
    
    # Load 8 values into registers
    mov (%rsi,%r8), %r9
    mov 8(%rsi,%r8), %r10
    mov 16(%rsi,%r8), %r11
    mov 24(%rsi,%r8), %r12
    mov 32(%rsi,%r8), %r13
    mov 40(%rsi,%r8), %r14
    mov 48(%rsi,%r8), %r15
    mov 56(%rsi,%r8), %rdx
    
    # Bitonic sorting network for 8 elements
    # Stage 1: compare and swap pairs at distance 4
    cmp %r13, %r9
    jle .L1_1
    mov %r9, %rax
    mov %r13, %r9
    mov %rax, %r13
.L1_1:
    cmp %r14, %r10
    jle .L1_2
    mov %r10, %rax
    mov %r14, %r10
    mov %rax, %r14
.L1_2:
    cmp %r15, %r11
    jle .L1_3
    mov %r11, %rax
    mov %r15, %r11
    mov %rax, %r15
.L1_3:
    cmp %rdx, %r12
    jle .L1_4
    mov %r12, %rax
    mov %rdx, %r12
    mov %rax, %rdx
.L1_4:
    
    # Stage 2: compare and swap pairs at distance 2
    cmp %r11, %r9
    jle .L2_1
    mov %r9, %rax
    mov %r11, %r9
    mov %rax, %r11
.L2_1:
    cmp %r12, %r10
    jle .L2_2
    mov %r10, %rax
    mov %r12, %r10
    mov %rax, %r12
.L2_2:
    cmp %r15, %r13
    jle .L2_3
    mov %r13, %rax
    mov %r15, %r13
    mov %rax, %r15
.L2_3:
    cmp %rdx, %r14
    jle .L2_4
    mov %r14, %rax
    mov %rdx, %r14
    mov %rax, %rdx
.L2_4:
    
    # Stage 3: compare and swap pairs at distance 1
    cmp %r10, %r9
    jle .L3_1
    mov %r9, %rax
    mov %r10, %r9
    mov %rax, %r10
.L3_1:
    cmp %r12, %r11
    jle .L3_2
    mov %r11, %rax
    mov %r12, %r11
    mov %rax, %r12
.L3_2:
    cmp %r14, %r13
    jle .L3_3
    mov %r13, %rax
    mov %r14, %r13
    mov %rax, %r14
.L3_3:
    cmp %rdx, %r15
    jle .L3_4
    mov %r15, %rax
    mov %rdx, %r15
    mov %rax, %rdx
.L3_4:
    
    # Stage 4: compare and swap pairs at distance 2
    cmp %r11, %r9
    jle .L4_1
    mov %r9, %rax
    mov %r11, %r9
    mov %rax, %r11
.L4_1:
    cmp %r12, %r10
    jle .L4_2
    mov %r10, %rax
    mov %r12, %r10
    mov %rax, %r12
.L4_2:
    cmp %r15, %r13
    jle .L4_3
    mov %r13, %rax
    mov %r15, %r13
    mov %rax, %r15
.L4_3:
    cmp %rdx, %r14
    jle .L4_4
    mov %r14, %rax
    mov %rdx, %r14
    mov %rax, %rdx
.L4_4:
    
    # Stage 5: compare and swap pairs at distance 1
    cmp %r10, %r9
    jle .L5_1
    mov %r9, %rax
    mov %r10, %r9
    mov %rax, %r10
.L5_1:
    cmp %r12, %r11
    jle .L5_2
    mov %r11, %rax
    mov %r12, %r11
    mov %rax, %r12
.L5_2:
    cmp %r14, %r13
    jle .L5_3
    mov %r13, %rax
    mov %r14, %r13
    mov %rax, %r14
.L5_3:
    cmp %rdx, %r15
    jle .L5_4
    mov %r15, %rax
    mov %rdx, %r15
    mov %rax, %rdx
.L5_4:
    
    # Write sorted values back
    mov %r9, (%rsi,%r8)
    mov %r10, 8(%rsi,%r8)
    mov %r11, 16(%rsi,%r8)
    mov %r12, 24(%rsi,%r8)
    mov %r13, 32(%rsi,%r8)
    mov %r14, 40(%rsi,%r8)
    mov %r15, 48(%rsi,%r8)
    mov %rdx, 56(%rsi,%r8)
    
    inc %rcx
    jmp .Lgroup_loop
    
.Ldone:
    ret
