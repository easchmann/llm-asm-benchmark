.globl sort8
.align 16
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    # Handle n == 0 or n == 8
    cmp $0, %rdi
    jle .L_done
    
    # Process groups of 8 elements
    xor %r8, %r8                # r8 = current group index
    
.L_group_loop:
    cmp %rdi, %r8
    jge .L_done
    
    # Load 8 elements into 4 XMM registers (2 longs per register)
    mov (%rsi, %r8, 8), %rax    # a[g*8]
    mov 8(%rsi, %r8, 8), %rcx   # a[g*8+1]
    mov 16(%rsi, %r8, 8), %rdx  # a[g*8+2]
    mov 24(%rsi, %r8, 8), %r9   # a[g*8+3]
    mov 32(%rsi, %r8, 8), %r10  # a[g*8+4]
    mov 40(%rsi, %r8, 8), %r11  # a[g*8+5]
    mov 48(%rsi, %r8, 8), %r12  # a[g*8+6]
    mov 56(%rsi, %r8, 8), %r13  # a[g*8+7]
    
    # Use stack to store the 8 values temporarily
    sub $64, %rsp
    mov %rax, (%rsp)
    mov %rcx, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %r9, 24(%rsp)
    mov %r10, 32(%rsp)
    mov %r11, 40(%rsp)
    mov %r12, 48(%rsp)
    mov %r13, 56(%rsp)
    
    # Sort 8 elements using comparison-based sorting
    # We'll do a simple sorting network optimized for 8 elements
    
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    mov (%rsp), %rax
    mov 8(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s1_1
    xchg %rax, %rcx
.L_s1_1:
    mov %rax, (%rsp)
    mov %rcx, 8(%rsp)
    
    mov 16(%rsp), %rax
    mov 24(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s1_2
    xchg %rax, %rcx
.L_s1_2:
    mov %rax, 16(%rsp)
    mov %rcx, 24(%rsp)
    
    mov 32(%rsp), %rax
    mov 40(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s1_3
    xchg %rax, %rcx
.L_s1_3:
    mov %rax, 32(%rsp)
    mov %rcx, 40(%rsp)
    
    mov 48(%rsp), %rax
    mov 56(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s1_4
    xchg %rax, %rcx
.L_s1_4:
    mov %rax, 48(%rsp)
    mov %rcx, 56(%rsp)
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    mov (%rsp), %rax
    mov 16(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s2_1
    xchg %rax, %rcx
.L_s2_1:
    mov %rax, (%rsp)
    mov %rcx, 16(%rsp)
    
    mov 8(%rsp), %rax
    mov 24(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s2_2
    xchg %rax, %rcx
.L_s2_2:
    mov %rax, 8(%rsp)
    mov %rcx, 24(%rsp)
    
    mov 32(%rsp), %rax
    mov 48(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s2_3
    xchg %rax, %rcx
.L_s2_3:
    mov %rax, 32(%rsp)
    mov %rcx, 48(%rsp)
    
    mov 40(%rsp), %rax
    mov 56(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s2_4
    xchg %rax, %rcx
.L_s2_4:
    mov %rax, 40(%rsp)
    mov %rcx, 56(%rsp)
    
    # Stage 3: Compare (1,2), (5,6)
    mov 8(%rsp), %rax
    mov 16(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s3_1
    xchg %rax, %rcx
.L_s3_1:
    mov %rax, 8(%rsp)
    mov %rcx, 16(%rsp)
    
    mov 40(%rsp), %rax
    mov 48(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s3_2
    xchg %rax, %rcx
.L_s3_2:
    mov %rax, 40(%rsp)
    mov %rcx, 48(%rsp)
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    mov (%rsp), %rax
    mov 32(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s4_1
    xchg %rax, %rcx
.L_s4_1:
    mov %rax, (%rsp)
    mov %rcx, 32(%rsp)
    
    mov 8(%rsp), %rax
    mov 40(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s4_2
    xchg %rax, %rcx
.L_s4_2:
    mov %rax, 8(%rsp)
    mov %rcx, 40(%rsp)
    
    mov 16(%rsp), %rax
    mov 48(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s4_3
    xchg %rax, %rcx
.L_s4_3:
    mov %rax, 16(%rsp)
    mov %rcx, 48(%rsp)
    
    mov 24(%rsp), %rax
    mov 56(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s4_4
    xchg %rax, %rcx
.L_s4_4:
    mov %rax, 24(%rsp)
    mov %rcx, 56(%rsp)
    
    # Stage 5: Compare (2,4), (3,5)
    mov 16(%rsp), %rax
    mov 32(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s5_1
    xchg %rax, %rcx
.L_s5_1:
    mov %rax, 16(%rsp)
    mov %rcx, 32(%rsp)
    
    mov 24(%rsp), %rax
    mov 40(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s5_2
    xchg %rax, %rcx
.L_s5_2:
    mov %rax, 24(%rsp)
    mov %rcx, 40(%rsp)
    
    # Stage 6: Compare (1,2), (3,4), (5,6)
    mov 8(%rsp), %rax
    mov 16(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s6_1
    xchg %rax, %rcx
.L_s6_1:
    mov %rax, 8(%rsp)
    mov %rcx, 16(%rsp)
    
    mov 24(%rsp), %rax
    mov 32(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s6_2
    xchg %rax, %rcx
.L_s6_2:
    mov %rax, 24(%rsp)
    mov %rcx, 32(%rsp)
    
    mov 40(%rsp), %rax
    mov 48(%rsp), %rcx
    cmp %rcx, %rax
    jle .L_s6_3
    xchg %rax, %rcx
.L_s6_3:
    mov %rax, 40(%rsp)
    mov %rcx, 48(%rsp)
    
    # Write back sorted values
    mov (%rsp), %rax
    mov %rax, (%rsi, %r8, 8)
    mov 8(%rsp), %rax
    mov %rax, 8(%rsi, %r8, 8)
    mov 16(%rsp), %rax
    mov %rax, 16(%rsi, %r8, 8)
    mov 24(%rsp), %rax
    mov %rax, 24(%rsi, %r8, 8)
    mov 32(%rsp), %rax
    mov %rax, 32(%rsi, %r8, 8)
    mov 40(%rsp), %rax
    mov %rax, 40(%rsi, %r8, 8)
    mov 48(%rsp), %rax
    mov %rax, 48(%rsi, %r8, 8)
    mov 56(%rsp), %rax
    mov %rax, 56(%rsi, %r8, 8)
    
    add $64, %rsp
    
    # Move to next group
    add $8, %r8
    jmp .L_group_loop
    
.L_done:
    ret
