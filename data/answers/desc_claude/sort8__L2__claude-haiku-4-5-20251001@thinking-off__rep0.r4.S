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
    shr $3, %rdi            # rdi = n/8 (number of groups)
    
.sort8_loop:
    cmp %rdi, %rcx
    jge .sort8_done
    
    # Calculate address: a + rcx*64
    mov %rcx, %rax
    shl $6, %rax            # multiply by 64
    add %rsi, %rax          # rax points to current group
    
    # Load 8 elements into registers
    movq (%rax), %r8        # a[0]
    movq 8(%rax), %r9       # a[1]
    movq 16(%rax), %r10     # a[2]
    movq 24(%rax), %r11     # a[3]
    movq 32(%rax), %r12     # a[4]
    movq 40(%rax), %r13     # a[5]
    movq 48(%rax), %r14     # a[6]
    movq 56(%rax), %r15     # a[7]
    
    # Bitonic sort network for 8 elements
    # Layer 1: pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle .L1_next
    xchg %r8, %r9
.L1_next:
    cmp %r11, %r10
    jle .L1_next2
    xchg %r10, %r11
.L1_next2:
    cmp %r13, %r12
    jle .L1_next3
    xchg %r12, %r13
.L1_next3:
    cmp %r15, %r14
    jle .L2_start
    xchg %r14, %r15
    
    # Layer 2: pairs (0,2), (1,3), (4,6), (5,7)
.L2_start:
    cmp %r10, %r8
    jle .L2_next
    xchg %r8, %r10
.L2_next:
    cmp %r11, %r9
    jle .L2_next2
    xchg %r9, %r11
.L2_next2:
    cmp %r14, %r12
    jle .L2_next3
    xchg %r12, %r14
.L2_next3:
    cmp %r15, %r13
    jle .L3_start
    xchg %r13, %r15
    
    # Layer 3: pairs (0,1), (2,3), (4,5), (6,7)
.L3_start:
    cmp %r9, %r8
    jle .L3_next
    xchg %r8, %r9
.L3_next:
    cmp %r11, %r10
    jle .L3_next2
    xchg %r10, %r11
.L3_next2:
    cmp %r13, %r12
    jle .L3_next3
    xchg %r12, %r13
.L3_next3:
    cmp %r15, %r14
    jle .L4_start
    xchg %r14, %r15
    
    # Layer 4: pairs (0,4), (1,5), (2,6), (3,7)
.L4_start:
    cmp %r12, %r8
    jle .L4_next
    xchg %r8, %r12
.L4_next:
    cmp %r13, %r9
    jle .L4_next2
    xchg %r9, %r13
.L4_next2:
    cmp %r14, %r10
    jle .L4_next3
    xchg %r10, %r14
.L4_next3:
    cmp %r15, %r11
    jle .L5_start
    xchg %r11, %r15
    
    # Layer 5: pairs (0,2), (1,3), (4,6), (5,7)
.L5_start:
    cmp %r10, %r8
    jle .L5_next
    xchg %r8, %r10
.L5_next:
    cmp %r11, %r9
    jle .L5_next2
    xchg %r9, %r11
.L5_next2:
    cmp %r14, %r12
    jle .L5_next3
    xchg %r12, %r14
.L5_next3:
    cmp %r15, %r13
    jle .L6_start
    xchg %r13, %r15
    
    # Layer 6: pairs (0,1), (2,3), (4,5), (6,7)
.L6_start:
    cmp %r9, %r8
    jle .L6_next
    xchg %r8, %r9
.L6_next:
    cmp %r11, %r10
    jle .L6_next2
    xchg %r10, %r11
.L6_next2:
    cmp %r13, %r12
    jle .L6_next3
    xchg %r12, %r13
.L6_next3:
    cmp %r15, %r14
    jle .write_back
    xchg %r14, %r15
    
    # Write back
.write_back:
    movq %r8, (%rax)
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
