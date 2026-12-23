.globl sort8
.type sort8, @function

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # We'll sort each group of 8 elements using a network sort
    # that works well with SSE2/AVX2 instructions
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r8 = number of groups (n/8)
    mov %rdi, %r8
    shr $3, %r8          # r8 = n / 8
    test %r8, %r8
    jz .sort8_done
    
    xor %r9, %r9         # r9 = group counter
    
.sort8_group_loop:
    cmp %r9, %r8
    jle .sort8_done
    
    # Load 8 elements into registers for this group
    # Calculate offset: r9 * 8 * 8 = r9 * 64 bytes
    mov %r9, %r10
    shl $6, %r10         # r10 = offset in bytes
    
    # Load 8 long values into r11-r14 (4 pairs)
    mov (%rsi, %r10), %r11
    mov 8(%rsi, %r10), %r12
    mov 16(%rsi, %r10), %r13
    mov 24(%rsi, %r10), %r14
    mov 32(%rsi, %r10), %r15
    mov 40(%rsi, %r10), %rax
    mov 48(%rsi, %r10), %rbx
    mov 56(%rsi, %r10), %rcx
    
    # Now sort these 8 values using a sorting network
    # We use comparators: if a > b, swap
    # This is a bitonic sort network for 8 elements
    
    # Stage 1: Compare pairs
    cmp %r12, %r11
    jle .s1_1
    xchg %r11, %r12
.s1_1:
    cmp %r14, %r13
    jle .s1_2
    xchg %r13, %r14
.s1_2:
    cmp %r15, %rax
    jbe .s1_3
    xchg %r15, %rax
.s1_3:
    cmp %rcx, %rbx
    jle .s1_4
    xchg %rbx, %rcx
.s1_4:
    
    # Stage 2: Compare with stride 2
    cmp %r13, %r11
    jle .s2_1
    xchg %r11, %r13
.s2_1:
    cmp %r14, %r12
    jbe .s2_2
    xchg %r12, %r14
.s2_2:
    cmp %rax, %rbx
    jle .s2_3
    xchg %rbx, %rax
.s2_3:
    cmp %rcx, %r15
    jbe .s2_4
    xchg %r15, %rcx
.s2_4:
    
    # Stage 3: Compare adjacent again
    cmp %r12, %r11
    jle .s3_1
    xchg %r11, %r12
.s3_1:
    cmp %r14, %r13
    jle .s3_2
    xchg %r13, %r14
.s3_2:
    cmp %rax, %rbx
    jbe .s3_3
    xchg %rbx, %rax
.s3_3:
    cmp %rcx, %r15
    jle .s3_4
    xchg %r15, %rcx
.s3_4:
    
    # Stage 4: Bigger strides
    cmp %r12, %r11
    jle .s4_1
    xchg %r11, %r12
.s4_1:
    cmp %r14, %r13
    jle .s4_2
    xchg %r13, %r14
.s4_2:
    cmp %r14, %r11
    jle .s4_3
    xchg %r11, %r14
.s4_3:
    cmp %r12, %r13
    jbe .s4_4
    xchg %r12, %r13
.s4_4:
    
    cmp %rcx, %rbx
    jle .s4_5
    xchg %rbx, %rcx
.s4_5:
    cmp %rax, %r15
    jbe .s4_6
    xchg %r15, %rax
.s4_6:
    cmp %rax, %rbx
    jle .s4_7
    xchg %rbx, %rax
.s4_7:
    cmp %rcx, %r15
    jbe .s4_8
    xchg %r15, %rcx
.s4_8:
    
    # Final stages to complete the sort
    cmp %rax, %r12
    jle .s5_1
    xchg %r12, %rax
.s5_1:
    cmp %rbx, %r13
    jbe .s5_2
    xchg %r13, %rbx
.s5_2:
    cmp %r14, %rcx
    jle .s5_3
    xchg %r14, %rcx
.s5_3:
    cmp %r15, %r11
    jbe .s5_4
    xchg %r11, %r15
.s5_4:
    
    # Final comparisons
    cmp %r12, %r11
    jle .s6_1
    xchg %r11, %r12
.s6_1:
    cmp %r14, %r13
    jle .s6_2
    xchg %r13, %r14
.s6_2:
    cmp %rax, %rbx
    jbe .s6_3
    xchg %rbx, %rax
.s6_3:
    cmp %rcx, %r15
    jle .s6_4
    xchg %r15, %rcx
.s6_4:
    
    # Store sorted values back
    mov %r11, (%rsi, %r10)
    mov %r12, 8(%rsi, %r10)
    mov %r13, 16(%rsi, %r10)
    mov %r14, 24(%rsi, %r10)
    mov %r15, 32(%rsi, %r10)
    mov %rax, 40(%rsi, %r10)
    mov %rbx, 48(%rsi, %r10)
    mov %rcx, 56(%rsi, %r10)
    
    inc %r9
    jmp .sort8_group_loop
    
.sort8_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
