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
    cmp %rcx, %rdi
    jle .sort8_done
    
    # Calculate address: a + rcx*64
    mov %rcx, %rax
    imul $64, %rax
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
    
    # Bitonic sort for 8 elements
    # Stage 1: Compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle 1f
    xchg %r8, %r9
1:  cmp %r11, %r10
    jle 2f
    xchg %r10, %r11
2:  cmp %r13, %r12
    jle 3f
    xchg %r12, %r13
3:  cmp %r15, %r14
    jle 4f
    xchg %r14, %r15
4:
    # Stage 2: Compare-exchange pairs (0,2), (1,3), (4,6), (5,7)
    cmp %r10, %r8
    jle 5f
    xchg %r8, %r10
5:  cmp %r11, %r9
    jle 6f
    xchg %r9, %r11
6:  cmp %r14, %r12
    jle 7f
    xchg %r12, %r14
7:  cmp %r15, %r13
    jle 8f
    xchg %r13, %r15
8:
    # Stage 3: Compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle 9f
    xchg %r8, %r9
9:  cmp %r11, %r10
    jle 10f
    xchg %r10, %r11
10: cmp %r13, %r12
    jle 11f
    xchg %r12, %r13
11: cmp %r15, %r14
    jle 12f
    xchg %r14, %r15
12:
    # Stage 4: Compare-exchange pairs (0,4), (1,5), (2,6), (3,7)
    cmp %r12, %r8
    jle 13f
    xchg %r8, %r12
13: cmp %r13, %r9
    jle 14f
    xchg %r9, %r13
14: cmp %r14, %r10
    jle 15f
    xchg %r10, %r14
15: cmp %r15, %r11
    jle 16f
    xchg %r11, %r15
16:
    # Stage 5: Compare-exchange pairs (0,2), (1,3), (4,6), (5,7)
    cmp %r10, %r8
    jle 17f
    xchg %r8, %r10
17: cmp %r11, %r9
    jle 18f
    xchg %r9, %r11
18: cmp %r14, %r12
    jle 19f
    xchg %r12, %r14
19: cmp %r15, %r13
    jle 20f
    xchg %r13, %r15
20:
    # Stage 6: Compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle 21f
    xchg %r8, %r9
21: cmp %r11, %r10
    jle 22f
    xchg %r10, %r11
22: cmp %r13, %r12
    jle 23f
    xchg %r12, %r13
23: cmp %r15, %r14
    jle 24f
    xchg %r14, %r15
24:
    # Write back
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
