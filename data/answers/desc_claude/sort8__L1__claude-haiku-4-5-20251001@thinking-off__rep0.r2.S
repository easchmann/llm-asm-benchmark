.globl sort8
.text

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Handle n = 0 edge case
    cmp $0, %rdi
    je .return
    
    # Process groups of 8 elements
    xor %r8, %r8           # r8 = current group index
    
.group_loop:
    # Check if we've processed all groups
    cmp %rdi, %r8
    jge .return
    
    # Load 8 elements starting at a[r8*8]
    lea 0(%rsi,%r8,8), %rax     # rax = &a[r8*8]
    
    # Load 8 long values into registers
    mov 0(%rax), %r9            # v[0]
    mov 8(%rax), %r10           # v[1]
    mov 16(%rax), %r11          # v[2]
    mov 24(%rax), %r12          # v[3]
    mov 32(%rax), %r13          # v[4]
    mov 40(%rax), %r14          # v[5]
    mov 48(%rax), %r15          # v[6]
    mov 56(%rax), %rbx          # v[7]
    
    # Bitonic sort network for 8 elements (ascending order)
    # Layer 1: depth 1, stride 1
    # Compare pairs: (0,1), (2,3), (4,5), (6,7)
    cmp %r10, %r9
    jle .L1_01
    xchg %r9, %r10
.L1_01:
    cmp %r12, %r11
    jle .L1_23
    xchg %r11, %r12
.L1_23:
    cmp %r14, %r13
    jle .L1_45
    xchg %r13, %r14
.L1_45:
    cmp %rbx, %r15
    jle .L1_67
    xchg %r15, %rbx
.L1_67:
    
    # Layer 2: depth 2, stride 2
    # Compare pairs: (0,2), (1,3), (4,6), (5,7)
    cmp %r11, %r9
    jle .L2_02
    xchg %r9, %r11
.L2_02:
    cmp %r12, %r10
    jle .L2_13
    xchg %r10, %r12
.L2_13:
    cmp %r14, %r13
    jle .L2_46
    xchg %r13, %r14
.L2_46:
    cmp %rbx, %r15
    jle .L2_57
    xchg %r15, %rbx
.L2_57:
    
    # Layer 3: depth 2, stride 1
    # Compare pairs: (1,2), (5,6)
    cmp %r11, %r10
    jle .L3_12
    xchg %r10, %r11
.L3_12:
    cmp %r14, %r13
    jle .L3_56
    xchg %r13, %r14
.L3_56:
    
    # Layer 4: depth 3, stride 4
    # Compare pairs: (0,4), (1,5), (2,6), (3,7)
    cmp %r13, %r9
    jle .L4_04
    xchg %r9, %r13
.L4_04:
    cmp %r14, %r10
    jle .L4_15
    xchg %r10, %r14
.L4_15:
    cmp %r15, %r11
    jle .L4_26
    xchg %r11, %r15
.L4_26:
    cmp %rbx, %r12
    jle .L4_37
    xchg %r12, %rbx
.L4_37:
    
    # Layer 5: depth 3, stride 2
    # Compare pairs: (2,4), (3,5)
    cmp %r13, %r11
    jle .L5_24
    xchg %r11, %r13
.L5_24:
    cmp %r14, %r12
    jle .L5_35
    xchg %r12, %r14
.L5_35:
    
    # Layer 6: depth 3, stride 1
    # Compare pairs: (1,2), (3,4), (5,6)
    cmp %r11, %r10
    jle .L6_12
    xchg %r10, %r11
.L6_12:
    cmp %r13, %r12
    jle .L6_34
    xchg %r12, %r13
.L6_34:
    cmp %r15, %r14
    jle .L6_56
    xchg %r14, %r15
.L6_56:
    
    # Write back sorted values
    mov %r9, 0(%rax)
    mov %r10, 8(%rax)
    mov %r11, 16(%rax)
    mov %r12, 24(%rax)
    mov %r13, 32(%rax)
    mov %r14, 40(%rax)
    mov %r15, 48(%rax)
    mov %rbx, 56(%rax)
    
    # Move to next group
    add $1, %r8
    jmp .group_loop
    
.return:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
