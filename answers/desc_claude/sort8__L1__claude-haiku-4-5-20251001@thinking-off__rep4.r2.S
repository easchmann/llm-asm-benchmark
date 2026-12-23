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
    
    # Load 8 elements into registers and stack
    mov (%rsi,%r8), %r9
    mov 8(%rsi,%r8), %r10
    mov 16(%rsi,%r8), %r11
    mov 24(%rsi,%r8), %r12
    mov 32(%rsi,%r8), %r13
    mov 40(%rsi,%r8), %r14
    mov 48(%rsi,%r8), %r15
    sub $8, %rsp
    mov 56(%rsi,%r8), %rax
    mov %rax, (%rsp)
    
    # Bitonic sort network for 8 elements
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmp %r10, %r9
    jle .L1_01
    xchg %r10, %r9
.L1_01:
    cmp %r12, %r11
    jle .L1_23
    xchg %r12, %r11
.L1_23:
    cmp %r14, %r13
    jle .L1_45
    xchg %r14, %r13
.L1_45:
    mov (%rsp), %rax
    cmp %rax, %r15
    jle .L1_67
    xchg %rax, %r15
    mov %rax, (%rsp)
.L1_67:
    
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmp %r11, %r9
    jle .L2_02
    xchg %r11, %r9
.L2_02:
    cmp %r12, %r10
    jle .L2_13
    xchg %r12, %r10
.L2_13:
    cmp %r14, %r13
    jle .L2_46
    xchg %r14, %r13
.L2_46:
    mov (%rsp), %rax
    cmp %rax, %r15
    jle .L2_57
    xchg %rax, %r15
    mov %rax, (%rsp)
.L2_57:
    
    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    cmp %r13, %r9
    jle .L3_04
    xchg %r13, %r9
.L3_04:
    cmp %r14, %r10
    jle .L3_15
    xchg %r14, %r10
.L3_15:
    cmp %r15, %r11
    jle .L3_26
    mov (%rsp), %rax
    xchg %rax, %r11
    mov %rax, (%rsp)
.L3_26:
    mov (%rsp), %rax
    cmp %rax, %r12
    jle .L3_37
    xchg %rax, %r12
    mov %rax, (%rsp)
.L3_37:
    
    # Stage 4: (0,1), (2,3), (4,5), (6,7)
    cmp %r10, %r9
    jle .L4_01
    xchg %r10, %r9
.L4_01:
    cmp %r12, %r11
    jle .L4_23
    xchg %r12, %r11
.L4_23:
    cmp %r14, %r13
    jle .L4_45
    xchg %r14, %r13
.L4_45:
    mov (%rsp), %rax
    cmp %rax, %r15
    jle .L4_67
    xchg %rax, %r15
    mov %rax, (%rsp)
.L4_67:
    
    # Stage 5: (1,2), (3,4), (5,6)
    cmp %r11, %r10
    jle .L5_12
    xchg %r11, %r10
.L5_12:
    cmp %r13, %r12
    jle .L5_34
    xchg %r13, %r12
.L5_34:
    cmp %r15, %r14
    jle .L5_56
    xchg %r15, %r14
.L5_56:
    
    # Stage 6: (0,1), (2,3), (4,5), (6,7)
    cmp %r10, %r9
    jle .L6_01
    xchg %r10, %r9
.L6_01:
    cmp %r12, %r11
    jle .L6_23
    xchg %r12, %r11
.L6_23:
    cmp %r14, %r13
    jle .L6_45
    xchg %r14, %r13
.L6_45:
    mov (%rsp), %rax
    cmp %rax, %r15
    jle .L6_67
    xchg %rax, %r15
    mov %rax, (%rsp)
.L6_67:
    
    # Write back sorted elements
    mov %r9, (%rsi,%r8)
    mov %r10, 8(%rsi,%r8)
    mov %r11, 16(%rsi,%r8)
    mov %r12, 24(%rsi,%r8)
    mov %r13, 32(%rsi,%r8)
    mov %r14, 40(%rsi,%r8)
    mov %r15, 48(%rsi,%r8)
    mov (%rsp), %rax
    mov %rax, 56(%rsi,%r8)
    
    add $8, %rsp
    
    inc %rcx
    jmp .Lgroup_loop
    
.Ldone:
    ret
