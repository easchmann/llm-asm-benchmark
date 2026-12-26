.globl sort8
.type sort8, @function

sort8:
    # rdi = n (number of elements)
    # rsi = *a (pointer to array)
    
    test %rdi, %rdi
    jz .done
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    
    xor %rcx, %rcx          # rcx = group index
    
.group_loop:
    # Check if we've processed all groups
    mov %rcx, %rax
    imul $8, %rax           # rax = rcx * 8 (elements processed)
    cmp %rax, %rdi
    jle .restore_and_done
    
    # Calculate address of current group: a + rcx*8*8
    mov %rcx, %rax
    shl $6, %rax            # rax = rcx * 64
    add %rsi, %rax          # rax points to start of group
    
    # Load 8 64-bit signed integers into r8-r15
    mov 0(%rax), %r8
    mov 8(%rax), %r9
    mov 16(%rax), %r10
    mov 24(%rax), %r11
    mov 32(%rax), %r12
    mov 40(%rax), %r13
    mov 48(%rax), %r14
    mov 56(%rax), %r15
    
    # Bitonic sort network for 8 elements
    # Stage 1: Sort pairs (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle 1f
    xchg %r8, %r9
1:
    cmp %r11, %r10
    jle 2f
    xchg %r10, %r11
2:
    cmp %r13, %r12
    jle 3f
    xchg %r12, %r13
3:
    cmp %r15, %r14
    jle 4f
    xchg %r14, %r15
4:
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmp %r10, %r8
    jle 5f
    xchg %r8, %r10
5:
    cmp %r11, %r9
    jle 6f
    xchg %r9, %r11
6:
    cmp %r14, %r12
    jle 7f
    xchg %r12, %r14
7:
    cmp %r15, %r13
    jle 8f
    xchg %r13, %r15
8:
    
    # Stage 3: Sort pairs again (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle 9f
    xchg %r8, %r9
9:
    cmp %r11, %r10
    jle 10f
    xchg %r10, %r11
10:
    cmp %r13, %r12
    jle 11f
    xchg %r12, %r13
11:
    cmp %r15, %r14
    jle 12f
    xchg %r14, %r15
12:
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    cmp %r12, %r8
    jle 13f
    xchg %r8, %r12
13:
    cmp %r13, %r9
    jle 14f
    xchg %r9, %r13
14:
    cmp %r14, %r10
    jle 15f
    xchg %r10, %r14
15:
    cmp %r15, %r11
    jle 16f
    xchg %r11, %r15
16:
    
    # Stage 5: Compare (0,2), (1,3), (4,6), (5,7)
    cmp %r10, %r8
    jle 17f
    xchg %r8, %r10
17:
    cmp %r11, %r9
    jle 18f
    xchg %r9, %r11
18:
    cmp %r14, %r12
    jle 19f
    xchg %r12, %r14
19:
    cmp %r15, %r13
    jle 20f
    xchg %r13, %r15
20:
    
    # Stage 6: Sort pairs again (0,1), (2,3), (4,5), (6,7)
    cmp %r9, %r8
    jle 21f
    xchg %r8, %r9
21:
    cmp %r11, %r10
    jle 22f
    xchg %r10, %r11
22:
    cmp %r13, %r12
    jle 23f
    xchg %r12, %r13
23:
    cmp %r15, %r14
    jle 24f
    xchg %r14, %r15
24:
    
    # Stage 7: Compare (0,1), (2,3), (4,5), (6,7) one more time for final sort
    cmp %r9, %r8
    jle 25f
    xchg %r8, %r9
25:
    cmp %r11, %r10
    jle 26f
    xchg %r10, %r11
26:
    cmp %r13, %r12
    jle 27f
    xchg %r12, %r13
27:
    cmp %r15, %r14
    jle 28f
    xchg %r14, %r15
28:
    
    # Store sorted values back
    mov %r8, 0(%rax)
    mov %r9, 8(%rax)
    mov %r10, 16(%rax)
    mov %r11, 24(%rax)
    mov %r12, 32(%rax)
    mov %r13, 40(%rax)
    mov %r14, 48(%rax)
    mov %r15, 56(%rax)
    
    # Next group
    add $1, %rcx
    jmp .group_loop
    
.restore_and_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    
.done:
    ret
