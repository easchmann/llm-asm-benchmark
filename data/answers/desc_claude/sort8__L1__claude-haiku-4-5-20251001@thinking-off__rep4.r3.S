.globl sort8

sort8:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    mov %rdi, %rax
    shr $3, %rax        # rax = number of groups
    test %rax, %rax
    jz .Ldone
    
    xor %rcx, %rcx      # rcx = group counter
    
.Lgroup_loop:
    cmp %rax, %rcx
    jge .Ldone
    
    # Calculate offset: 8 * rcx * 8 = rcx * 64
    mov %rcx, %r8
    shl $6, %r8
    
    # Load 8 values onto stack
    sub $64, %rsp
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
    
    # Bitonic sort using stack values
    # Stage 1: compare pairs (0,1), (2,3), (4,5), (6,7)
    mov (%rsp), %r9
    mov 8(%rsp), %r10
    cmp %r10, %r9
    jle .L1_1
    mov %r10, (%rsp)
    mov %r9, 8(%rsp)
.L1_1:
    mov 16(%rsp), %r9
    mov 24(%rsp), %r10
    cmp %r10, %r9
    jle .L1_2
    mov %r10, 16(%rsp)
    mov %r9, 24(%rsp)
.L1_2:
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    cmp %r10, %r9
    jle .L1_3
    mov %r10, 32(%rsp)
    mov %r9, 40(%rsp)
.L1_3:
    mov 48(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L1_4
    mov %r10, 48(%rsp)
    mov %r9, 56(%rsp)
.L1_4:
    
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    mov (%rsp), %r9
    mov 16(%rsp), %r10
    cmp %r10, %r9
    jle .L2_1
    mov %r10, (%rsp)
    mov %r9, 16(%rsp)
.L2_1:
    mov 8(%rsp), %r9
    mov 24(%rsp), %r10
    cmp %r10, %r9
    jle .L2_2
    mov %r10, 8(%rsp)
    mov %r9, 24(%rsp)
.L2_2:
    mov 32(%rsp), %r9
    mov 48(%rsp), %r10
    cmp %r10, %r9
    jle .L2_3
    mov %r10, 32(%rsp)
    mov %r9, 48(%rsp)
.L2_3:
    mov 40(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L2_4
    mov %r10, 40(%rsp)
    mov %r9, 56(%rsp)
.L2_4:
    
    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    mov (%rsp), %r9
    mov 32(%rsp), %r10
    cmp %r10, %r9
    jle .L3_1
    mov %r10, (%rsp)
    mov %r9, 32(%rsp)
.L3_1:
    mov 8(%rsp), %r9
    mov 40(%rsp), %r10
    cmp %r10, %r9
    jle .L3_2
    mov %r10, 8(%rsp)
    mov %r9, 40(%rsp)
.L3_2:
    mov 16(%rsp), %r9
    mov 48(%rsp), %r10
    cmp %r10, %r9
    jle .L3_3
    mov %r10, 16(%rsp)
    mov %r9, 48(%rsp)
.L3_3:
    mov 24(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L3_4
    mov %r10, 24(%rsp)
    mov %r9, 56(%rsp)
.L3_4:
    
    # Stage 4: (0,1), (2,3), (4,5), (6,7)
    mov (%rsp), %r9
    mov 8(%rsp), %r10
    cmp %r10, %r9
    jle .L4_1
    mov %r10, (%rsp)
    mov %r9, 8(%rsp)
.L4_1:
    mov 16(%rsp), %r9
    mov 24(%rsp), %r10
    cmp %r10, %r9
    jle .L4_2
    mov %r10, 16(%rsp)
    mov %r9, 24(%rsp)
.L4_2:
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    cmp %r10, %r9
    jle .L4_3
    mov %r10, 32(%rsp)
    mov %r9, 40(%rsp)
.L4_3:
    mov 48(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L4_4
    mov %r10, 48(%rsp)
    mov %r9, 56(%rsp)
.L4_4:
    
    # Stage 5: (1,2), (3,4), (5,6)
    mov 8(%rsp), %r9
    mov 16(%rsp), %r10
    cmp %r10, %r9
    jle .L5_1
    mov %r10, 8(%rsp)
    mov %r9, 16(%rsp)
.L5_1:
    mov 24(%rsp), %r9
    mov 32(%rsp), %r10
    cmp %r10, %r9
    jle .L5_2
    mov %r10, 24(%rsp)
    mov %r9, 32(%rsp)
.L5_2:
    mov 40(%rsp), %r9
    mov 48(%rsp), %r10
    cmp %r10, %r9
    jle .L5_3
    mov %r10, 40(%rsp)
    mov %r9, 48(%rsp)
.L5_3:
    
    # Stage 6: (0,1), (2,3), (4,5), (6,7)
    mov (%rsp), %r9
    mov 8(%rsp), %r10
    cmp %r10, %r9
    jle .L6_1
    mov %r10, (%rsp)
    mov %r9, 8(%rsp)
.L6_1:
    mov 16(%rsp), %r9
    mov 24(%rsp), %r10
    cmp %r10, %r9
    jle .L6_2
    mov %r10, 16(%rsp)
    mov %r9, 24(%rsp)
.L6_2:
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    cmp %r10, %r9
    jle .L6_3
    mov %r10, 32(%rsp)
    mov %r9, 40(%rsp)
.L6_3:
    mov 48(%rsp), %r9
    mov 56(%rsp), %r10
    cmp %r10, %r9
    jle .L6_4
    mov %r10, 48(%rsp)
    mov %r9, 56(%rsp)
.L6_4:
    
    # Write sorted values back
    mov %r8, %r9        # restore r8 with group offset
    mov %rcx, %r8
    shl $6, %r8
    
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
    
    add $64, %rsp
    
    inc %rcx
    jmp .Lgroup_loop
    
.Ldone:
    ret
