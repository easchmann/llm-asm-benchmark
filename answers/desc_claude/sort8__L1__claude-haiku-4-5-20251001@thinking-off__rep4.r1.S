.globl sort8

sort8:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Calculate number of groups: n / 8
    mov %rdi, %rax
    shr $3, %rax        # rax = number of groups
    test %rax, %rax
    jz .Ldone
    
    xor %rcx, %rcx      # rcx = group counter
    
.Lgroup_loop:
    cmp %rax, %rcx
    jge .Ldone
    
    # Calculate offset for current group: rcx * 64 bytes (8 longs * 8 bytes)
    mov %rcx, %r8
    shl $6, %r8         # r8 = group offset in bytes
    
    # Load 8 elements into stack-allocated space (using rsp)
    # We'll use memory locations relative to rsp for sorting
    sub $64, %rsp       # Allocate 64 bytes on stack
    
    mov (%rsi,%r8), %r9
    mov %r9, (%rsp)
    mov 8(%rsi,%r8), %r9
    mov %r9, 8(%rsp)
    mov 16(%rsi,%r8), %r9
    mov %r9, 16(%rsp)
    mov 24(%rsi,%r8), %r9
    mov %r9, 24(%rsp)
    mov 32(%rsi,%r8), %r9
    mov %r9, 32(%rsp)
    mov 40(%rsi,%r8), %r9
    mov %r9, 40(%rsp)
    mov 48(%rsi,%r8), %r9
    mov %r9, 48(%rsp)
    mov 56(%rsi,%r8), %r9
    mov %r9, 56(%rsp)
    
    # Now sort using bitonic sort on stack memory
    # Stage 1: pairs (0,1), (2,3), (4,5), (6,7)
    mov (%rsp), %r9
    mov 8(%rsp), %r10
    cmp %r10, %r9
    jle .L1_01
    mov %r10, (%rsp)
    mov %r9, 8(%rsp)
.L1_01:
    mov 16(%rsp), %r9
    mov 24(%rsp), %r10
    cmp %r10, %r9
    jle .L1_23
    mov %r10, 16(%rsp)
    mov %r9, 24(%rsp)
.L1_23:
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    cmp %r10, %r9
    jle .L1_45
    mov %r10, 32(%rsp)
    mov %r9, 40(%rsp)
.L1_45:
    mov 48(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L1_67
    mov %r10, 48(%rsp)
    mov %r9, 56(%rsp)
.L1_67:
    
    # Stage 2: pairs (0,2), (1,3), (4,6), (5,7)
    mov (%rsp), %r9
    mov 16(%rsp), %r10
    cmp %r10, %r9
    jle .L2_02
    mov %r10, (%rsp)
    mov %r9, 16(%rsp)
.L2_02:
    mov 8(%rsp), %r9
    mov 24(%rsp), %r10
    cmp %r10, %r9
    jle .L2_13
    mov %r10, 8(%rsp)
    mov %r9, 24(%rsp)
.L2_13:
    mov 32(%rsp), %r9
    mov 48(%rsp), %r10
    cmp %r10, %r9
    jle .L2_46
    mov %r10, 32(%rsp)
    mov %r9, 48(%rsp)
.L2_46:
    mov 40(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L2_57
    mov %r10, 40(%rsp)
    mov %r9, 56(%rsp)
.L2_57:
    
    # Stage 3: pairs (0,4), (1,5), (2,6), (3,7)
    mov (%rsp), %r9
    mov 32(%rsp), %r10
    cmp %r10, %r9
    jle .L3_04
    mov %r10, (%rsp)
    mov %r9, 32(%rsp)
.L3_04:
    mov 8(%rsp), %r9
    mov 40(%rsp), %r10
    cmp %r10, %r9
    jle .L3_15
    mov %r10, 8(%rsp)
    mov %r9, 40(%rsp)
.L3_15:
    mov 16(%rsp), %r9
    mov 48(%rsp), %r10
    cmp %r10, %r9
    jle .L3_26
    mov %r10, 16(%rsp)
    mov %r9, 48(%rsp)
.L3_26:
    mov 24(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L3_37
    mov %r10, 24(%rsp)
    mov %r9, 56(%rsp)
.L3_37:
    
    # Stage 4: pairs (0,1), (2,3), (4,5), (6,7)
    mov (%rsp), %r9
    mov 8(%rsp), %r10
    cmp %r10, %r9
    jle .L4_01
    mov %r10, (%rsp)
    mov %r9, 8(%rsp)
.L4_01:
    mov 16(%rsp), %r9
    mov 24(%rsp), %r10
    cmp %r10, %r9
    jle .L4_23
    mov %r10, 16(%rsp)
    mov %r9, 24(%rsp)
.L4_23:
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    cmp %r10, %r9
    jle .L4_45
    mov %r10, 32(%rsp)
    mov %r9, 40(%rsp)
.L4_45:
    mov 48(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L4_67
    mov %r10, 48(%rsp)
    mov %r9, 56(%rsp)
.L4_67:
    
    # Stage 5: pairs (1,2), (3,4), (5,6)
    mov 8(%rsp), %r9
    mov 16(%rsp), %r10
    cmp %r10, %r9
    jle .L5_12
    mov %r10, 8(%rsp)
    mov %r9, 16(%rsp)
.L5_12:
    mov 24(%rsp), %r9
    mov 32(%rsp), %r10
    cmp %r10, %r9
    jle .L5_34
    mov %r10, 24(%rsp)
    mov %r9, 32(%rsp)
.L5_34:
    mov 40(%rsp), %r9
    mov 48(%rsp), %r10
    cmp %r10, %r9
    jle .L5_56
    mov %r10, 40(%rsp)
    mov %r9, 48(%rsp)
.L5_56:
    
    # Stage 6: pairs (0,1), (2,3), (4,5), (6,7)
    mov (%rsp), %r9
    mov 8(%rsp), %r10
    cmp %r10, %r9
    jle .L6_01
    mov %r10, (%rsp)
    mov %r9, 8(%rsp)
.L6_01:
    mov 16(%rsp), %r9
    mov 24(%rsp), %r10
    cmp %r10, %r9
    jle .L6_23
    mov %r10, 16(%rsp)
    mov %r9, 24(%rsp)
.L6_23:
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    cmp %r10, %r9
    jle .L6_45
    mov %r10, 32(%rsp)
    mov %r9, 40(%rsp)
.L6_45:
    mov 48(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L6_67
    mov %r10, 48(%rsp)
    mov %r9, 56(%rsp)
.L6_67:
    
    # Write back sorted elements
    mov (%rsp), %r9
    mov %r9, (%rsi,%r8)
    mov 8(%rsp), %r9
    mov %r9, 8(%rsi,%r8)
    mov 16(%rsp), %r9
    mov %r9, 16(%rsi,%r8)
    mov 24(%rsp), %r9
    mov %r9, 24(%rsi,%r8)
    mov 32(%rsp), %r9
    mov %r9, 32(%rsi,%r8)
    mov 40(%rsp), %r9
    mov %r9, 40(%rsi,%r8)
    mov 48(%rsp), %r9
    mov %r9, 48(%rsi,%r8)
    mov 56(%rsp), %r9
    mov %r9, 56(%rsi,%r8)
    
    add $64, %rsp        # Deallocate stack space
    
    inc %rcx
    jmp .Lgroup_loop
    
.Ldone:
    ret
