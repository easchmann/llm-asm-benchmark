.globl sort8
.type sort8, @function

sort8:
    # rdi = n (number of elements)
    # rsi = *a (pointer to array)
    
    test %rdi, %rdi
    jz .done
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    
    xor %rcx, %rcx          # rcx = group index
    
.group_loop:
    # Check if we've processed all groups
    mov %rcx, %rax
    imul $8, %rax           # rax = rcx * 8 (elements processed)
    cmp %rax, %rdi
    jge .next_group
    jmp .restore_and_done
    
.next_group:
    # Calculate address of current group: a + rcx*8*8
    mov %rcx, %rax
    shl $6, %rax            # rax = rcx * 64
    add %rsi, %rax          # rax points to start of group
    
    # Load 8 64-bit signed integers into r8-r15
    mov 0(%rax), %r8
    mov 8(%rax), %r9
    mov 16(%rax), %r10
    mov 24(%rax), %r11
    mov 32(%rax), %r12
    mov 40(%rax), %r13
    mov 48(%rax), %r14
    mov 56(%rax), %r15
    
    # Bitonic sort network for 8 elements
    # Level 1: Compare and swap (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle .L1_1
    xchg %r8, %r9
.L1_1:
    cmp %r11, %r10
    jle .L1_2
    xchg %r10, %r11
.L1_2:
    cmp %r13, %r12
    jle .L1_3
    xchg %r12, %r13
.L1_3:
    cmp %r15, %r14
    jle .L1_4
    xchg %r14, %r15
.L1_4:
    
    # Level 2: Compare and swap (0,2), (1,3), (4,6), (5,7)
    cmp %r10, %r8
    jle .L2_1
    xchg %r8, %r10
.L2_1:
    cmp %r11, %r9
    jle .L2_2
    xchg %r9, %r11
.L2_2:
    cmp %r14, %r12
    jle .L2_3
    xchg %r12, %r14
.L2_3:
    cmp %r15, %r13
    jle .L2_4
    xchg %r13, %r15
.L2_4:
    
    # Level 3: Compare and swap (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle .L3_1
    xchg %r8, %r9
.L3_1:
    cmp %r11, %r10
    jle .L3_2
    xchg %r10, %r11
.L3_2:
    cmp %r13, %r12
    jle .L3_3
    xchg %r12, %r13
.L3_3:
    cmp %r15, %r14
    jle .L3_4
    xchg %r14, %r15
.L3_4:
    
    # Level 4: Compare and swap (0,4), (1,5), (2,6), (3,7)
    cmp %r12, %r8
    jle .L4_1
    xchg %r8, %r12
.L4_1:
    cmp %r13, %r9
    jle .L4_2
    xchg %r9, %r13
.L4_2:
    cmp %r14, %r10
    jle .L4_3
    xchg %r10, %r14
.L4_3:
    cmp %r15, %r11
    jle .L4_4
    xchg %r11, %r15
.L4_4:
    
    # Level 5: Compare and swap (0,2), (1,3), (4,6), (5,7)
    cmp %r10, %r8
    jle .L5_1
    xchg %r8, %r10
.L5_1:
    cmp %r11, %r9
    jle .L5_2
    xchg %r9, %r11
.L5_2:
    cmp %r14, %r12
    jle .L5_3
    xchg %r12, %r14
.L5_3:
    cmp %r15, %r13
    jle .L5_4
    xchg %r13, %r15
.L5_4:
    
    # Level 6: Compare and swap (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle .L6_1
    xchg %r8, %r9
.L6_1:
    cmp %r11, %r10
    jle .L6_2
    xchg %r10, %r11
.L6_2:
    cmp %r13, %r12
    jle .L6_3
    xchg %r12, %r13
.L6_3:
    cmp %r15, %r14
    jle .L6_4
    xchg %r14, %r15
.L6_4:
    
    # Store sorted values back
    mov %r8, 0(%rax)
    mov %r9, 8(%rax)
    mov %r10, 16(%rax)
    mov %r11, 24(%rax)
    mov %r12, 32(%rax)
    mov %r13, 40(%rax)
    mov %r14, 48(%rax)
    mov %r15, 56(%rax)
    
    # Next group
    add $1, %rcx
    jmp .group_loop
    
.restore_and_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    
.done:
    ret
