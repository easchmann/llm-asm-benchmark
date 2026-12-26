.globl sort8
.text

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Handle n = 0 edge case
    cmp $0, %rdi
    je .return
    
    # Process groups of 8 elements
    xor %r8, %r8           # r8 = group counter
    
.group_loop:
    # Check if we've processed all groups
    cmp %rdi, %r8
    jge .return
    
    # Load 8 elements starting at a[r8]
    lea 0(%rsi,%r8,8), %rax     # rax = &a[r8]
    
    # Load 8 long values into registers
    # We'll use r9-r16 to hold the 8 elements
    mov 0(%rax), %r9            # a[0]
    mov 8(%rax), %r10           # a[1]
    mov 16(%rax), %r11          # a[2]
    mov 24(%rax), %r12          # a[3]
    mov 32(%rax), %r13          # a[4]
    mov 40(%rax), %r14          # a[5]
    mov 48(%rax), %r15          # a[6]
    mov 56(%rax), %rcx          # a[7]
    
    # Perform sorting network for 8 elements
    # Using bitonic sort network (efficient for 8 elements)
    
    # Stage 1: Compare and swap pairs
    # Compare (0,1), (2,3), (4,5), (6,7)
    cmp %r10, %r9
    jle .skip_01
    mov %r9, %rdx
    mov %r10, %r9
    mov %rdx, %r10
.skip_01:
    
    cmp %r12, %r11
    jle .skip_23
    mov %r11, %rdx
    mov %r12, %r11
    mov %rdx, %r12
.skip_23:
    
    cmp %r14, %r13
    jle .skip_45
    mov %r13, %rdx
    mov %r14, %r13
    mov %rdx, %r14
.skip_45:
    
    cmp %rcx, %r15
    jle .skip_67
    mov %r15, %rdx
    mov %rcx, %r15
    mov %rdx, %rcx
.skip_67:
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmp %r11, %r9
    jle .skip_02
    mov %r9, %rdx
    mov %r11, %r9
    mov %rdx, %r11
.skip_02:
    
    cmp %r12, %r10
    jle .skip_13
    mov %r10, %rdx
    mov %r12, %r10
    mov %rdx, %r12
.skip_13:
    
    cmp %r14, %r13
    jle .skip_46
    mov %r13, %rdx
    mov %r14, %r13
    mov %rdx, %r14
.skip_46:
    
    cmp %rcx, %r15
    jle .skip_57
    mov %r15, %rdx
    mov %rcx, %r15
    mov %rdx, %rcx
.skip_57:
    
    # Stage 3: Compare (1,2)
    cmp %r11, %r10
    jle .skip_12
    mov %r10, %rdx
    mov %r11, %r10
    mov %rdx, %r11
.skip_12:
    
    cmp %r14, %r13
    jle .skip_56
    mov %r13, %rdx
    mov %r14, %r13
    mov %rdx, %r14
.skip_56:
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    cmp %r13, %r9
    jle .skip_04
    mov %r9, %rdx
    mov %r13, %r9
    mov %rdx, %r13
.skip_04:
    
    cmp %r14, %r10
    jle .skip_15
    mov %r10, %rdx
    mov %r14, %r10
    mov %rdx, %r14
.skip_15:
    
    cmp %r15, %r11
    jle .skip_26
    mov %r11, %rdx
    mov %r15, %r11
    mov %rdx, %r15
.skip_26:
    
    cmp %rcx, %r12
    jle .skip_37
    mov %r12, %rdx
    mov %rcx, %r12
    mov %rdx, %rcx
.skip_37:
    
    # Stage 5: Compare (2,4), (3,5)
    cmp %r13, %r11
    jle .skip_24
    mov %r11, %rdx
    mov %r13, %r11
    mov %rdx, %r13
.skip_24:
    
    cmp %r14, %r12
    jle .skip_35
    mov %r12, %rdx
    mov %r14, %r12
    mov %rdx, %r14
.skip_35:
    
    # Stage 6: Compare (1,2), (3,4), (5,6)
    cmp %r11, %r10
    jle .skip_12b
    mov %r10, %rdx
    mov %r11, %r10
    mov %rdx, %r11
.skip_12b:
    
    cmp %r13, %r12
    jle .skip_34
    mov %r12, %rdx
    mov %r13, %r12
    mov %rdx, %r13
.skip_34:
    
    cmp %r15, %r14
    jle .skip_56b
    mov %r14, %rdx
    mov %r15, %r14
    mov %rdx, %r15
.skip_56b:
    
    # Write back sorted values
    mov %r9, 0(%rax)
    mov %r10, 8(%rax)
    mov %r11, 16(%rax)
    mov %r12, 24(%rax)
    mov %r13, 32(%rax)
    mov %r14, 40(%rax)
    mov %r15, 48(%rax)
    mov %rcx, 56(%rax)
    
    # Move to next group
    add $8, %r8
    jmp .group_loop
    
.return:
    ret
