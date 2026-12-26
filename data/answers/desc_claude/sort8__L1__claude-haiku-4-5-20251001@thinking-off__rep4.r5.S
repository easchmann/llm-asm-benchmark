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
    mov 56(%rsi,%r8), %rbx
    
    # Bitonic sorting network for 8 elements
    # Stage 1: compare and swap pairs at distance 4
    cmp %r13, %r9
    jle .L1_1
    xchg %r9, %r13
.L1_1:
    cmp %r14, %r10
    jle .L1_2
    xchg %r10, %r14
.L1_2:
    cmp %r15, %r11
    jle .L1_3
    xchg %r11, %r15
.L1_3:
    cmp %rbx, %r12
    jle .L1_4
    xchg %r12, %rbx
.L1_4:
    
    # Stage 2: compare and swap pairs at distance 2
    cmp %r11, %r9
    jle .L2_1
    xchg %r9, %r11
.L2_1:
    cmp %r12, %r10
    jle .L2_2
    xchg %r10, %r12
.L2_2:
    cmp %r15, %r13
    jle .L2_3
    xchg %r13, %r15
.L2_3:
    cmp %rbx, %r14
    jle .L2_4
    xchg %r14, %rbx
.L2_4:
    
    # Stage 3: compare and swap pairs at distance 1
    cmp %r10, %r9
    jle .L3_1
    xchg %r9, %r10
.L3_1:
    cmp %r12, %r11
    jle .L3_2
    xchg %r11, %r12
.L3_2:
    cmp %r14, %r13
    jle .L3_3
    xchg %r13, %r14
.L3_3:
    cmp %rbx, %r15
    jle .L3_4
    xchg %r15, %rbx
.L3_4:
    
    # Stage 4: compare and swap pairs at distance 2
    cmp %r11, %r9
    jle .L4_1
    xchg %r9, %r11
.L4_1:
    cmp %r12, %r10
    jle .L4_2
    xchg %r10, %r12
.L4_2:
    cmp %r15, %r13
    jle .L4_3
    xchg %r13, %r15
.L4_3:
    cmp %rbx, %r14
    jle .L4_4
    xchg %r14, %rbx
.L4_4:
    
    # Stage 5: compare and swap pairs at distance 1
    cmp %r10, %r9
    jle .L5_1
    xchg %r9, %r10
.L5_1:
    cmp %r12, %r11
    jle .L5_2
    xchg %r11, %r12
.L5_2:
    cmp %r14, %r13
    jle .L5_3
    xchg %r13, %r14
.L5_3:
    cmp %rbx, %r15
    jle .L5_4
    xchg %r15, %rbx
.L5_4:
    
    # Write sorted values back
    mov %r9, (%rsi,%r8)
    mov %r10, 8(%rsi,%r8)
    mov %r11, 16(%rsi,%r8)
    mov %r12, 24(%rsi,%r8)
    mov %r13, 32(%rsi,%r8)
    mov %r14, 40(%rsi,%r8)
    mov %r15, 48(%rsi,%r8)
    mov %rbx, 56(%rsi,%r8)
    
    inc %rcx
    jmp .Lgroup_loop
    
.Ldone:
    ret
