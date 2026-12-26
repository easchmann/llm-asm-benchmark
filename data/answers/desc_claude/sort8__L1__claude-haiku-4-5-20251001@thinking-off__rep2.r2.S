.globl sort8
.align 16
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    # Save callee-saved registers
    push %rbx
    push %r12
    
    cmp $0, %rdi
    jle .L_done
    
    xor %r8, %r8                # r8 = current group index (caller-saved)
    
.L_group_loop:
    cmp %rdi, %r8
    jge .L_done
    
    # Load 8 elements into registers
    mov (%rsi, %r8, 8), %rax    # a[0]
    mov 8(%rsi, %r8, 8), %rcx   # a[1]
    mov 16(%rsi, %r8, 8), %rdx  # a[2]
    mov 24(%rsi, %r8, 8), %r9   # a[3]
    mov 32(%rsi, %r8, 8), %r10  # a[4]
    mov 40(%rsi, %r8, 8), %r11  # a[5]
    mov 48(%rsi, %r8, 8), %rbx  # a[6] (caller-saved)
    mov 56(%rsi, %r8, 8), %r12  # a[7] (caller-saved)
    
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmp %rcx, %rax
    jle .L_s1_1
    xchg %rax, %rcx
.L_s1_1:
    cmp %r9, %rdx
    jle .L_s1_2
    xchg %rdx, %r9
.L_s1_2:
    cmp %r11, %r10
    jle .L_s1_3
    xchg %r10, %r11
.L_s1_3:
    cmp %r12, %rbx
    jle .L_s1_4
    xchg %rbx, %r12
.L_s1_4:
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmp %rdx, %rax
    jle .L_s2_1
    xchg %rax, %rdx
.L_s2_1:
    cmp %r9, %rcx
    jle .L_s2_2
    xchg %rcx, %r9
.L_s2_2:
    cmp %rbx, %r10
    jle .L_s2_3
    xchg %r10, %rbx
.L_s2_3:
    cmp %r12, %r11
    jle .L_s2_4
    xchg %r11, %r12
.L_s2_4:
    
    # Stage 3: Compare (1,2), (5,6)
    cmp %rdx, %rcx
    jle .L_s3_1
    xchg %rcx, %rdx
.L_s3_1:
    cmp %rbx, %r11
    jle .L_s3_2
    xchg %r11, %rbx
.L_s3_2:
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    cmp %r10, %rax
    jle .L_s4_1
    xchg %rax, %r10
.L_s4_1:
    cmp %r11, %rcx
    jle .L_s4_2
    xchg %rcx, %r11
.L_s4_2:
    cmp %rbx, %rdx
    jle .L_s4_3
    xchg %rdx, %rbx
.L_s4_3:
    cmp %r12, %r9
    jle .L_s4_4
    xchg %r9, %r12
.L_s4_4:
    
    # Stage 5: Compare (2,4), (3,5)
    cmp %r10, %rdx
    jle .L_s5_1
    xchg %rdx, %r10
.L_s5_1:
    cmp %r11, %r9
    jle .L_s5_2
    xchg %r9, %r11
.L_s5_2:
    
    # Stage 6: Compare (1,2), (3,4), (5,6)
    cmp %rdx, %rcx
    jle .L_s6_1
    xchg %rcx, %rdx
.L_s6_1:
    cmp %r10, %r9
    jle .L_s6_2
    xchg %r9, %r10
.L_s6_2:
    cmp %rbx, %r11
    jle .L_s6_3
    xchg %r11, %rbx
.L_s6_3:
    
    # Write back sorted values
    mov %rax, (%rsi, %r8, 8)
    mov %rcx, 8(%rsi, %r8, 8)
    mov %rdx, 16(%rsi, %r8, 8)
    mov %r9, 24(%rsi, %r8, 8)
    mov %r10, 32(%rsi, %r8, 8)
    mov %r11, 40(%rsi, %r8, 8)
    mov %rbx, 48(%rsi, %r8, 8)
    mov %r12, 56(%rsi, %r8, 8)
    
    # Move to next group
    add $8, %r8
    jmp .L_group_loop
    
.L_done:
    # Restore callee-saved registers
    pop %r12
    pop %rbx
    ret
