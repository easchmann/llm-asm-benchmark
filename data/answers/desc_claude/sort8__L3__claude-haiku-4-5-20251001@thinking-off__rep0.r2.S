.globl sort8
.text

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    test %rdi, %rdi
    jz .done
    
    xor %r8, %r8            # r8 = current group index
    
.group_loop:
    cmp %r8, %rdi
    jle .done
    
    # Load 8 elements
    mov (%rsi, %r8, 8), %rax    # a[0]
    mov 8(%rsi, %r8, 8), %rbx   # a[1]
    mov 16(%rsi, %r8, 8), %rcx  # a[2]
    mov 24(%rsi, %r8, 8), %rdx  # a[3]
    mov 32(%rsi, %r8, 8), %r9   # a[4]
    mov 40(%rsi, %r8, 8), %r10  # a[5]
    mov 48(%rsi, %r8, 8), %r11  # a[6]
    mov 56(%rsi, %r8, 8), %r12  # a[7]
    
    # Bitonic sort - stage 1: sort 2-element groups
    # Compare (0,1)
    cmp %rbx, %rax
    jle .s1_skip1
    xchg %rax, %rbx
.s1_skip1:
    # Compare (2,3)
    cmp %rdx, %rcx
    jle .s1_skip2
    xchg %rcx, %rdx
.s1_skip2:
    # Compare (4,5)
    cmp %r10, %r9
    jle .s1_skip3
    xchg %r9, %r10
.s1_skip3:
    # Compare (6,7)
    cmp %r12, %r11
    jle .s1_skip4
    xchg %r11, %r12
.s1_skip4:
    
    # Stage 2: merge 2-element groups into 4-element bitonic sequences
    # Compare (0,2)
    cmp %rcx, %rax
    jle .s2_skip1
    xchg %rax, %rcx
.s2_skip1:
    # Compare (1,3)
    cmp %rdx, %rbx
    jle .s2_skip2
    xchg %rbx, %rdx
.s2_skip2:
    # Compare (4,6)
    cmp %r11, %r9
    jle .s2_skip3
    xchg %r9, %r11
.s2_skip3:
    # Compare (5,7)
    cmp %r12, %r10
    jle .s2_skip4
    xchg %r10, %r12
.s2_skip4:
    
    # Stage 3: complete 4-element sort
    # Compare (1,2)
    cmp %rcx, %rbx
    jle .s3_skip1
    xchg %rbx, %rcx
.s3_skip1:
    # Compare (5,6)
    cmp %r11, %r10
    jle .s3_skip2
    xchg %r10, %r11
.s3_skip2:
    
    # Stage 4: merge two 4-element sorted sequences
    # Compare (0,4)
    cmp %r9, %rax
    jle .s4_skip1
    xchg %rax, %r9
.s4_skip1:
    # Compare (1,5)
    cmp %r10, %rbx
    jle .s4_skip2
    xchg %rbx, %r10
.s4_skip2:
    # Compare (2,6)
    cmp %r11, %rcx
    jle .s4_skip3
    xchg %rcx, %r11
.s4_skip3:
    # Compare (3,7)
    cmp %r12, %rdx
    jle .s4_skip4
    xchg %rdx, %r12
.s4_skip4:
    
    # Stage 5: sort within merged groups
    # Compare (2,4)
    cmp %r9, %rcx
    jle .s5_skip1
    xchg %rcx, %r9
.s5_skip1:
    # Compare (3,5)
    cmp %r10, %rdx
    jle .s5_skip2
    xchg %rdx, %r10
.s5_skip2:
    
    # Stage 6: continue sorting
    # Compare (1,2)
    cmp %rcx, %rbx
    jle .s6_skip1
    xchg %rbx, %rcx
.s6_skip1:
    # Compare (5,6)
    cmp %r11, %r10
    jle .s6_skip2
    xchg %r10, %r11
.s6_skip2:
    
    # Stage 7: more sorting
    # Compare (3,4)
    cmp %r9, %rdx
    jle .s7_skip1
    xchg %rdx, %r9
.s7_skip1:
    # Compare (6,7)
    cmp %r12, %r11
    jle .s7_skip2
    xchg %r11, %r12
.s7_skip2:
    
    # Stage 8: final comparisons
    # Compare (4,5)
    cmp %r10, %r9
    jle .s8_skip1
    xchg %r9, %r10
.s8_skip1:
    
    # Store sorted values back
    mov %rax, (%rsi, %r8, 8)
    mov %rbx, 8(%rsi, %r8, 8)
    mov %rcx, 16(%rsi, %r8, 8)
    mov %rdx, 24(%rsi, %r8, 8)
    mov %r9, 32(%rsi, %r8, 8)
    mov %r10, 40(%rsi, %r8, 8)
    mov %r11, 48(%rsi, %r8, 8)
    mov %r12, 56(%rsi, %r8, 8)
    
    add $8, %r8
    jmp .group_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
