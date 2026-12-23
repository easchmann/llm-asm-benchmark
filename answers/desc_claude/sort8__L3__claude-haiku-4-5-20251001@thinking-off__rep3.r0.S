.globl sort8

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Handle n = 0
    test %rdi, %rdi
    jz .done
    
    # rax will be the group index counter
    xor %rax, %rax
    
.group_loop:
    # Check if we've processed all groups
    cmp %rdi, %rax
    jge .done
    
    # Load 8 longs into two 256-bit registers (4 elements each)
    # First 4 elements: ymm0
    # Second 4 elements: ymm1
    mov (%rsi, %rax, 8), %r8    # a[0]
    mov 8(%rsi, %rax, 8), %r9   # a[1]
    mov 16(%rsi, %rax, 8), %r10 # a[2]
    mov 24(%rsi, %rax, 8), %r11 # a[3]
    mov 32(%rsi, %rax, 8), %r12 # a[4]
    mov 40(%rsi, %rax, 8), %r13 # a[5]
    mov 48(%rsi, %rax, 8), %r14 # a[6]
    mov 56(%rsi, %rax, 8), %r15 # a[7]
    
    # Perform bitonic sort on 8 elements using registers
    # Compare and swap elements
    
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    mov %r8, %rcx
    cmp %r9, %rcx
    jle .skip_swap_01
    xchg %r8, %r9
.skip_swap_01:
    mov %r10, %rcx
    cmp %r11, %rcx
    jle .skip_swap_23
    xchg %r10, %r11
.skip_swap_23:
    mov %r12, %rcx
    cmp %r13, %rcx
    jle .skip_swap_45
    xchg %r12, %r13
.skip_swap_45:
    mov %r14, %rcx
    cmp %r15, %rcx
    jle .skip_swap_67
    xchg %r14, %r15
.skip_swap_67:
    
    # Stage 2: Compare pairs (0,2), (1,3), (4,6), (5,7)
    mov %r8, %rcx
    cmp %r10, %rcx
    jle .skip_swap_02
    xchg %r8, %r10
.skip_swap_02:
    mov %r9, %rcx
    cmp %r11, %rcx
    jle .skip_swap_13
    xchg %r9, %r11
.skip_swap_13:
    mov %r12, %rcx
    cmp %r14, %rcx
    jle .skip_swap_46
    xchg %r12, %r14
.skip_swap_46:
    mov %r13, %rcx
    cmp %r15, %rcx
    jle .skip_swap_57
    xchg %r13, %r15
.skip_swap_57:
    
    # Stage 3: Compare pairs (0,1), (2,3), (4,5), (6,7)
    mov %r8, %rcx
    cmp %r9, %rcx
    jle .skip_swap_01b
    xchg %r8, %r9
.skip_swap_01b:
    mov %r10, %rcx
    cmp %r11, %rcx
    jle .skip_swap_23b
    xchg %r10, %r11
.skip_swap_23b:
    mov %r12, %rcx
    cmp %r13, %rcx
    jle .skip_swap_45b
    xchg %r12, %r13
.skip_swap_45b:
    mov %r14, %rcx
    cmp %r15, %rcx
    jle .skip_swap_67b
    xchg %r14, %r15
.skip_swap_67b:
    
    # Stage 4: Compare pairs (0,4), (1,5), (2,6), (3,7)
    mov %r8, %rcx
    cmp %r12, %rcx
    jle .skip_swap_04
    xchg %r8, %r12
.skip_swap_04:
    mov %r9, %rcx
    cmp %r13, %rcx
    jle .skip_swap_15
    xchg %r9, %r13
.skip_swap_15:
    mov %r10, %rcx
    cmp %r14, %rcx
    jle .skip_swap_26
    xchg %r10, %r14
.skip_swap_26:
    mov %r11, %rcx
    cmp %r15, %rcx
    jle .skip_swap_37
    xchg %r11, %r15
.skip_swap_37:
    
    # Stage 5: Compare pairs (0,2), (1,3), (4,6), (5,7)
    mov %r8, %rcx
    cmp %r10, %rcx
    jle .skip_swap_02b
    xchg %r8, %r10
.skip_swap_02b:
    mov %r9, %rcx
    cmp %r11, %rcx
    jle .skip_swap_13b
    xchg %r9, %r11
.skip_swap_13b:
    mov %r12, %rcx
    cmp %r14, %rcx
    jle .skip_swap_46b
    xchg %r12, %r14
.skip_swap_46b:
    mov %r13, %rcx
    cmp %r15, %rcx
    jle .skip_swap_57b
    xchg %r13, %r15
.skip_swap_57b:
    
    # Stage 6: Compare pairs (0,1), (2,3), (4,5), (6,7)
    mov %r8, %rcx
    cmp %r9, %rcx
    jle .skip_swap_01c
    xchg %r8, %r9
.skip_swap_01c:
    mov %r10, %rcx
    cmp %r11, %rcx
    jle .skip_swap_23c
    xchg %r10, %r11
.skip_swap_23c:
    mov %r12, %rcx
    cmp %r13, %rcx
    jle .skip_swap_45c
    xchg %r12, %r13
.skip_swap_45c:
    mov %r14, %rcx
    cmp %r15, %rcx
    jle .skip_swap_67c
    xchg %r14, %r15
.skip_swap_67c:
    
    # Store sorted elements back
    mov %r8, (%rsi, %rax, 8)
    mov %r9, 8(%rsi, %rax, 8)
    mov %r10, 16(%rsi, %rax, 8)
    mov %r11, 24(%rsi, %rax, 8)
    mov %r12, 32(%rsi, %rax, 8)
    mov %r13, 40(%rsi, %rax, 8)
    mov %r14, 48(%rsi, %rax, 8)
    mov %r15, 56(%rsi, %rax, 8)
    
    # Move to next group (8 elements)
    add $8, %rax
    jmp .group_loop
    
.done:
    ret
