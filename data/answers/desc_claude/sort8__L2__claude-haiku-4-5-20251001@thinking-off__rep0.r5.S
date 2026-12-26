.globl sort8

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    xor %rcx, %rcx          # rcx = group counter
    mov %rdi, %r11          # r11 = n
    shr $3, %r11            # r11 = n/8 (number of groups)
    
.sort8_loop:
    cmp %r11, %rcx
    jge .sort8_done
    
    # Calculate address: a + rcx*64 (rcx*8*8)
    mov %rcx, %rax
    imul $64, %rax
    add %rsi, %rax          # rax points to current group
    
    # Load 8 elements into registers
    movq 0(%rax), %r8
    movq 8(%rax), %r9
    movq 16(%rax), %r10
    movq 24(%rax), %r11
    movq 32(%rax), %r12
    movq 40(%rax), %r13
    movq 48(%rax), %r14
    movq 56(%rax), %r15
    
    # Bitonic sort network for 8 elements
    # Stage 1: Compare (0,1), (2,3), (4,5), (6,7)
    mov %r8, %rax
    cmp %r9, %rax
    jle .s1_1
    mov %r9, %r8
    mov %rax, %r9
.s1_1:
    mov %r10, %rax
    cmp %r11, %rax
    jle .s1_2
    mov %r11, %r10
    mov %rax, %r11
.s1_2:
    mov %r12, %rax
    cmp %r13, %rax
    jle .s1_3
    mov %r13, %r12
    mov %rax, %r13
.s1_3:
    mov %r14, %rax
    cmp %r15, %rax
    jle .s2_start
    mov %r15, %r14
    mov %rax, %r15
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
.s2_start:
    mov %r8, %rax
    cmp %r10, %rax
    jle .s2_1
    mov %r10, %r8
    mov %rax, %r10
.s2_1:
    mov %r9, %rax
    cmp %r11, %rax
    jle .s2_2
    mov %r11, %r9
    mov %rax, %r11
.s2_2:
    mov %r12, %rax
    cmp %r14, %rax
    jle .s2_3
    mov %r14, %r12
    mov %rax, %r14
.s2_3:
    mov %r13, %rax
    cmp %r15, %rax
    jle .s3_start
    mov %r15, %r13
    mov %rax, %r15
    
    # Stage 3: Compare (0,1), (2,3), (4,5), (6,7)
.s3_start:
    mov %r8, %rax
    cmp %r9, %rax
    jle .s3_1
    mov %r9, %r8
    mov %rax, %r9
.s3_1:
    mov %r10, %rax
    cmp %r11, %rax
    jle .s3_2
    mov %r11, %r10
    mov %rax, %r11
.s3_2:
    mov %r12, %rax
    cmp %r13, %rax
    jle .s3_3
    mov %r13, %r12
    mov %rax, %r13
.s3_3:
    mov %r14, %rax
    cmp %r15, %rax
    jle .s4_start
    mov %r15, %r14
    mov %rax, %r15
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
.s4_start:
    mov %r8, %rax
    cmp %r12, %rax
    jle .s4_1
    mov %r12, %r8
    mov %rax, %r12
.s4_1:
    mov %r9, %rax
    cmp %r13, %rax
    jle .s4_2
    mov %r13, %r9
    mov %rax, %r13
.s4_2:
    mov %r10, %rax
    cmp %r14, %rax
    jle .s4_3
    mov %r14, %r10
    mov %rax, %r14
.s4_3:
    mov %r11, %rax
    cmp %r15, %rax
    jle .s5_start
    mov %r15, %r11
    mov %rax, %r15
    
    # Stage 5: Compare (0,2), (1,3), (4,6), (5,7)
.s5_start:
    mov %r8, %rax
    cmp %r10, %rax
    jle .s5_1
    mov %r10, %r8
    mov %rax, %r10
.s5_1:
    mov %r9, %rax
    cmp %r11, %rax
    jle .s5_2
    mov %r11, %r9
    mov %rax, %r11
.s5_2:
    mov %r12, %rax
    cmp %r14, %rax
    jle .s5_3
    mov %r14, %r12
    mov %rax, %r14
.s5_3:
    mov %r13, %rax
    cmp %r15, %rax
    jle .s6_start
    mov %r15, %r13
    mov %rax, %r15
    
    # Stage 6: Compare (0,1), (2,3), (4,5), (6,7)
.s6_start:
    mov %r8, %rax
    cmp %r9, %rax
    jle .s6_1
    mov %r9, %r8
    mov %rax, %r9
.s6_1:
    mov %r10, %rax
    cmp %r11, %rax
    jle .s6_2
    mov %r11, %r10
    mov %rax, %r11
.s6_2:
    mov %r12, %rax
    cmp %r13, %rax
    jle .s6_3
    mov %r13, %r12
    mov %rax, %r13
.s6_3:
    mov %r14, %rax
    cmp %r15, %rax
    jle .write_back
    mov %r15, %r14
    mov %rax, %r15
    
    # Write back sorted elements
.write_back:
    movq %r8, 0(%rax)
    movq %r9, 8(%rax)
    movq %r10, 16(%rax)
    movq %r11, 24(%rax)
    movq %r12, 32(%rax)
    movq %r13, 40(%rax)
    movq %r14, 48(%rax)
    movq %r15, 56(%rax)
    
    # Next group
    inc %rcx
    jmp .sort8_loop
    
.sort8_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    mov %rbp, %rsp
    pop %rbp
    ret
