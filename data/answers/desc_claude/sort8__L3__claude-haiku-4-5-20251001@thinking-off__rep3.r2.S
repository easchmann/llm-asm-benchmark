.globl sort8

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Handle n = 0
    test %rdi, %rdi
    jz .done
    
    # rax will be the byte offset counter (starts at 0)
    xor %rax, %rax
    
    # rcx will be the total byte count (n * 8)
    mov %rdi, %rcx
    shl $3, %rcx
    
.group_loop:
    # Check if we've processed all groups
    cmp %rcx, %rax
    jge .done
    
    # Load 8 longs into registers
    mov (%rsi, %rax), %r8     # a[0]
    mov 8(%rsi, %rax), %r9    # a[1]
    mov 16(%rsi, %rax), %r10  # a[2]
    mov 24(%rsi, %rax), %r11  # a[3]
    mov 32(%rsi, %rax), %r12  # a[4]
    mov 40(%rsi, %rax), %r13  # a[5]
    mov 48(%rsi, %rax), %r14  # a[6]
    mov 56(%rsi, %rax), %r15  # a[7]
    
    # Bitonic sort on 8 elements
    
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle .skip_swap_01
    xchg %r8, %r9
.skip_swap_01:
    cmp %r11, %r10
    jle .skip_swap_23
    xchg %r10, %r11
.skip_swap_23:
    cmp %r13, %r12
    jle .skip_swap_45
    xchg %r12, %r13
.skip_swap_45:
    cmp %r15, %r14
    jle .skip_swap_67
    xchg %r14, %r15
.skip_swap_67:
    
    # Stage 2: Compare pairs (0,2), (1,3), (4,6), (5,7)
    cmp %r10, %r8
    jle .skip_swap_02
    xchg %r8, %r10
.skip_swap_02:
    cmp %r11, %r9
    jle .skip_swap_13
    xchg %r9, %r11
.skip_swap_13:
    cmp %r14, %r12
    jle .skip_swap_46
    xchg %r12, %r14
.skip_swap_46:
    cmp %r15, %r13
    jle .skip_swap_57
    xchg %r13, %r15
.skip_swap_57:
    
    # Stage 3: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle .skip_swap_01b
    xchg %r8, %r9
.skip_swap_01b:
    cmp %r11, %r10
    jle .skip_swap_23b
    xchg %r10, %r11
.skip_swap_23b:
    cmp %r13, %r12
    jle .skip_swap_45b
    xchg %r12, %r13
.skip_swap_45b:
    cmp %r15, %r14
    jle .skip_swap_67b
    xchg %r14, %r15
.skip_swap_67b:
    
    # Stage 4: Compare pairs (0,4), (1,5), (2,6), (3,7)
    cmp %r12, %r8
    jle .skip_swap_04
    xchg %r8, %r12
.skip_swap_04:
    cmp %r13, %r9
    jle .skip_swap_15
    xchg %r9, %r13
.skip_swap_15:
    cmp %r14, %r10
    jle .skip_swap_26
    xchg %r10, %r14
.skip_swap_26:
    cmp %r15, %r11
    jle .skip_swap_37
    xchg %r11, %r15
.skip_swap_37:
    
    # Stage 5: Compare pairs (0,2), (1,3), (4,6), (5,7)
    cmp %r10, %r8
    jle .skip_swap_02b
    xchg %r8, %r10
.skip_swap_02b:
    cmp %r11, %r9
    jle .skip_swap_13b
    xchg %r9, %r11
.skip_swap_13b:
    cmp %r14, %r12
    jle .skip_swap_46b
    xchg %r12, %r14
.skip_swap_46b:
    cmp %r15, %r13
    jle .skip_swap_57b
    xchg %r13, %r15
.skip_swap_57b:
    
    # Stage 6: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle .skip_swap_01c
    xchg %r8, %r9
.skip_swap_01c:
    cmp %r11, %r10
    jle .skip_swap_23c
    xchg %r10, %r11
.skip_swap_23c:
    cmp %r13, %r12
    jle .skip_swap_45c
    xchg %r12, %r13
.skip_swap_45c:
    cmp %r15, %r14
    jle .skip_swap_67c
    xchg %r14, %r15
.skip_swap_67c:
    
    # Store sorted elements back
    mov %r8, (%rsi, %rax)
    mov %r9, 8(%rsi, %rax)
    mov %r10, 16(%rsi, %rax)
    mov %r11, 24(%rsi, %rax)
    mov %r12, 32(%rsi, %rax)
    mov %r13, 40(%rsi, %rax)
    mov %r14, 48(%rsi, %rax)
    mov %r15, 56(%rsi, %rax)
    
    # Move to next group (64 bytes = 8 elements * 8 bytes)
    add $64, %rax
    jmp .group_loop
    
.done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
