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
    mov %r8, %rbx
    cmp %r9, %rbx
    jle 1f
    xchg %r8, %r9
1:  mov %r10, %rbx
    cmp %r11, %rbx
    jle 2f
    xchg %r10, %r11
2:  mov %r12, %rbx
    cmp %r13, %rbx
    jle 3f
    xchg %r12, %r13
3:  mov %r14, %rbx
    cmp %r15, %rbx
    jle 4f
    xchg %r14, %r15
4:
    # Layer 2: pairs (0,2), (1,3), (4,6), (5,7)
    mov %r8, %rbx
    cmp %r10, %rbx
    jle 5f
    xchg %r8, %r10
5:  mov %r9, %rbx
    cmp %r11, %rbx
    jle 6f
    xchg %r9, %r11
6:  mov %r12, %rbx
    cmp %r14, %rbx
    jle 7f
    xchg %r12, %r14
7:  mov %r13, %rbx
    cmp %r15, %rbx
    jle 8f
    xchg %r13, %r15
8:
    # Layer 3: pairs (0,1), (2,3), (4,5), (6,7)
    mov %r8, %rbx
    cmp %r9, %rbx
    jle 9f
    xchg %r8, %r9
9:  mov %r10, %rbx
    cmp %r11, %rbx
    jle 10f
    xchg %r10, %r11
10: mov %r12, %rbx
    cmp %r13, %rbx
    jle 11f
    xchg %r12, %r13
11: mov %r14, %rbx
    cmp %r15, %rbx
    jle 12f
    xchg %r14, %r15
12:
    # Layer 4: pairs (0,4), (1,5), (2,6), (3,7)
    mov %r8, %rbx
    cmp %r12, %rbx
    jle 13f
    xchg %r8, %r12
13: mov %r9, %rbx
    cmp %r13, %rbx
    jle 14f
    xchg %r9, %r13
14: mov %r10, %rbx
    cmp %r14, %rbx
    jle 15f
    xchg %r10, %r14
15: mov %r11, %rbx
    cmp %r15, %rbx
    jle 16f
    xchg %r11, %r15
16:
    # Layer 5: pairs (0,2), (1,3), (4,6), (5,7)
    mov %r8, %rbx
    cmp %r10, %rbx
    jle 17f
    xchg %r8, %r10
17: mov %r9, %rbx
    cmp %r11, %rbx
    jle 18f
    xchg %r9, %r11
18: mov %r12, %rbx
    cmp %r14, %rbx
    jle 19f
    xchg %r12, %r14
19: mov %r13, %rbx
    cmp %r15, %rbx
    jle 20f
    xchg %r13, %r15
20:
    # Layer 6: pairs (0,1), (2,3), (4,5), (6,7)
    mov %r8, %rbx
    cmp %r9, %rbx
    jle 21f
    xchg %r8, %r9
21: mov %r10, %rbx
    cmp %r11, %rbx
    jle 22f
    xchg %r10, %r11
22: mov %r12, %rbx
    cmp %r13, %rbx
    jle 23f
    xchg %r12, %r13
23: mov %r14, %rbx
    cmp %r15, %rbx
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
