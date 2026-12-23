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
    xor %r8, %r8           # r8 = current index
    
.group_loop:
    # Check if we've processed all groups
    cmp %rdi, %r8
    jge .return
    
    # Load 8 elements starting at a[r8]
    lea 0(%rsi,%r8,8), %rax     # rax = &a[r8]
    
    # Load 8 long values into registers
    mov 0(%rax), %r9            # a[0]
    mov 8(%rax), %r10           # a[1]
    mov 16(%rax), %r11          # a[2]
    mov 24(%rax), %r12          # a[3]
    mov 32(%rax), %r13          # a[4]
    mov 40(%rax), %r14          # a[5]
    mov 48(%rax), %r15          # a[6]
    mov 56(%rax), %rbx          # a[7]
    
    # Bitonic sort network for 8 elements
    # Stage 1: Compare and swap pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r10, %r9
    jle .s1_skip_01
    mov %r9, %rcx
    mov %r10, %r9
    mov %rcx, %r10
.s1_skip_01:
    
    cmp %r12, %r11
    jle .s1_skip_23
    mov %r11, %rcx
    mov %r12, %r11
    mov %rcx, %r12
.s1_skip_23:
    
    cmp %r14, %r13
    jle .s1_skip_45
    mov %r13, %rcx
    mov %r14, %r13
    mov %rcx, %r14
.s1_skip_45:
    
    cmp %rbx, %r15
    jle .s1_skip_67
    mov %r15, %rcx
    mov %rbx, %r15
    mov %rcx, %rbx
.s1_skip_67:
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmp %r11, %r9
    jle .s2_skip_02
    mov %r9, %rcx
    mov %r11, %r9
    mov %rcx, %r11
.s2_skip_02:
    
    cmp %r12, %r10
    jle .s2_skip_13
    mov %r10, %rcx
    mov %r12, %r10
    mov %rcx, %r12
.s2_skip_13:
    
    cmp %r14, %r13
    jle .s2_skip_46
    mov %r13, %rcx
    mov %r14, %r13
    mov %rcx, %r14
.s2_skip_46:
    
    cmp %rbx, %r15
    jle .s2_skip_57
    mov %r15, %rcx
    mov %rbx, %r15
    mov %rcx, %rbx
.s2_skip_57:
    
    # Stage 3: Compare (1,2), (5,6)
    cmp %r11, %r10
    jle .s3_skip_12
    mov %r10, %rcx
    mov %r11, %r10
    mov %rcx, %r11
.s3_skip_12:
    
    cmp %r14, %r13
    jle .s3_skip_56
    mov %r13, %rcx
    mov %r14, %r13
    mov %rcx, %r14
.s3_skip_56:
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    cmp %r13, %r9
    jle .s4_skip_04
    mov %r9, %rcx
    mov %r13, %r9
    mov %rcx, %r13
.s4_skip_04:
    
    cmp %r14, %r10
    jle .s4_skip_15
    mov %r10, %rcx
    mov %r14, %r10
    mov %rcx, %r14
.s4_skip_15:
    
    cmp %r15, %r11
    jle .s4_skip_26
    mov %r11, %rcx
    mov %r15, %r11
    mov %rcx, %r15
.s4_skip_26:
    
    cmp %rbx, %r12
    jle .s4_skip_37
    mov %r12, %rcx
    mov %rbx, %r12
    mov %rcx, %rbx
.s4_skip_37:
    
    # Stage 5: Compare (2,4), (3,5)
    cmp %r13, %r11
    jle .s5_skip_24
    mov %r11, %rcx
    mov %r13, %r11
    mov %rcx, %r13
.s5_skip_24:
    
    cmp %r14, %r12
    jle .s5_skip_35
    mov %r12, %rcx
    mov %r14, %r12
    mov %rcx, %r14
.s5_skip_35:
    
    # Stage 6: Compare (1,2), (3,4), (5,6)
    cmp %r11, %r10
    jle .s6_skip_12
    mov %r10, %rcx
    mov %r11, %r10
    mov %rcx, %r11
.s6_skip_12:
    
    cmp %r13, %r12
    jle .s6_skip_34
    mov %r12, %rcx
    mov %r13, %r12
    mov %rcx, %r13
.s6_skip_34:
    
    cmp %r15, %r14
    jle .s6_skip_56
    mov %r14, %rcx
    mov %r15, %r14
    mov %rcx, %r15
.s6_skip_56:
    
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
    add $8, %r8
    jmp .group_loop
    
.return:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
