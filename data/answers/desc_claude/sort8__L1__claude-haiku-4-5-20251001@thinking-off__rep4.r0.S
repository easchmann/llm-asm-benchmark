.globl sort8

sort8:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # We need to sort groups of 8 consecutive elements
    # Each group will be sorted independently using a sorting network
    
    # Calculate number of groups: n / 8
    mov %rdi, %rax
    shr $3, %rax        # rax = n / 8
    test %rax, %rax
    jz .Ldone
    
    xor %rcx, %rcx      # rcx = group counter
    
.Lgroup_loop:
    cmp %rax, %rcx
    jge .Ldone
    
    # Load 8 elements starting at a[8*rcx]
    mov %rcx, %r8
    shl $6, %r8         # r8 = rcx * 64 (8 * 8 bytes)
    
    # Load 8 longs into registers: r9-r16
    mov (%rsi,%r8), %r9
    mov 8(%rsi,%r8), %r10
    mov 16(%rsi,%r8), %r11
    mov 24(%rsi,%r8), %r12
    mov 32(%rsi,%r8), %r13
    mov 40(%rsi,%r8), %r14
    mov 48(%rsi,%r8), %r15
    mov 56(%rsi,%r8), %rbx
    
    # Sorting network for 8 elements (Batcher's bitonic sort)
    # Stage 1: Compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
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
    
    # Stage 2: Compare-exchange pairs (0,2), (1,3), (4,6), (5,7)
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
    
    # Stage 3: Compare-exchange pairs (0,4), (1,5), (2,6), (3,7)
    cmp %r13, %r9
    jle .L3_04
    xchg %r9, %r13
.L3_04:
    cmp %r14, %r10
    jle .L3_15
    xchg %r10, %r14
.L3_15:
    cmp %r15, %r11
    jle .L3_26
    xchg %r11, %r15
.L3_26:
    cmp %rbx, %r12
    jle .L3_37
    xchg %r12, %rbx
.L3_37:
    
    # Stage 4: Compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r10, %r9
    jle .L4_01
    xchg %r9, %r10
.L4_01:
    cmp %r12, %r11
    jle .L4_23
    xchg %r11, %r12
.L4_23:
    cmp %r14, %r13
    jle .L4_45
    xchg %r13, %r14
.L4_45:
    cmp %rbx, %r15
    jle .L4_67
    xchg %r15, %rbx
.L4_67:
    
    # Stage 5: Compare-exchange pairs (1,2), (3,4), (5,6)
    cmp %r11, %r10
    jle .L5_12
    xchg %r10, %r11
.L5_12:
    cmp %r13, %r12
    jle .L5_34
    xchg %r12, %r13
.L5_34:
    cmp %r15, %r14
    jle .L5_56
    xchg %r14, %r15
.L5_56:
    
    # Stage 6: Compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r10, %r9
    jle .L6_01
    xchg %r9, %r10
.L6_01:
    cmp %r12, %r11
    jle .L6_23
    xchg %r11, %r12
.L6_23:
    cmp %r14, %r13
    jle .L6_45
    xchg %r13, %r14
.L6_45:
    cmp %rbx, %r15
    jle .L6_67
    xchg %r15, %rbx
.L6_67:
    
    # Write back the sorted elements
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
