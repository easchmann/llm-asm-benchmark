.globl sort8

/*
 * sort8(long n, long *a)
 * rdi = n (number of elements, multiple of 8)
 * rsi = a (pointer to array of longs)
 *
 * Sort each group of 8 consecutive elements in ascending order.
 */
sort8:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Handle trivial case */
    cmp $0, %rdi
    jle .done
    
    /* Calculate number of groups: n / 8 */
    mov %rdi, %rcx
    shr $3, %rcx            /* rcx = number of groups */
    
    xor %r8, %r8            /* r8 = group index */
    
.group_loop:
    cmp %r8, %rcx
    jle .done
    
    /* Load 8 elements into registers */
    mov (%rsi, %r8, 8), %r9     /* a[0] */
    mov 8(%rsi, %r8, 8), %r10   /* a[1] */
    mov 16(%rsi, %r8, 8), %r11  /* a[2] */
    mov 24(%rsi, %r8, 8), %r12  /* a[3] */
    mov 32(%rsi, %r8, 8), %r13  /* a[4] */
    mov 40(%rsi, %r8, 8), %r14  /* a[5] */
    mov 48(%rsi, %r8, 8), %r15  /* a[6] */
    mov 56(%rsi, %r8, 8), %rax  /* a[7] */
    
    /* Sort 8 elements using bitonic sort network */
    /* Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7) */
    mov %r9, %rbx
    cmp %r10, %rbx
    jle 1f
    mov %r10, %r9
    mov %rbx, %r10
1:
    mov %r11, %rbx
    cmp %r12, %rbx
    jle 2f
    mov %r12, %r11
    mov %rbx, %r12
2:
    mov %r13, %rbx
    cmp %r14, %rbx
    jle 3f
    mov %r14, %r13
    mov %rbx, %r14
3:
    mov %r15, %rbx
    cmp %rax, %rbx
    jle 4f
    mov %rax, %r15
    mov %rbx, %rax
4:
    /* Stage 2: Compare (0,2), (1,3), (4,6), (5,7) */
    mov %r9, %rbx
    cmp %r11, %rbx
    jle 5f
    mov %r11, %r9
    mov %rbx, %r11
5:
    mov %r10, %rbx
    cmp %r12, %rbx
    jle 6f
    mov %r12, %r10
    mov %rbx, %r12
6:
    mov %r13, %rbx
    cmp %r15, %rbx
    jle 7f
    mov %r15, %r13
    mov %rbx, %r15
7:
    mov %r14, %rbx
    cmp %rax, %rbx
    jle 8f
    mov %rax, %r14
    mov %rbx, %rax
8:
    /* Stage 3: Compare (0,4), (1,5), (2,6), (3,7) */
    mov %r9, %rbx
    cmp %r13, %rbx
    jle 9f
    mov %r13, %r9
    mov %rbx, %r13
9:
    mov %r10, %rbx
    cmp %r14, %rbx
    jle 10f
    mov %r14, %r10
    mov %rbx, %r14
10:
    mov %r11, %rbx
    cmp %r15, %rbx
    jle 11f
    mov %r15, %r11
    mov %rbx, %r15
11:
    mov %r12, %rbx
    cmp %rax, %rbx
    jle 12f
    mov %rax, %r12
    mov %rbx, %rax
12:
    /* Stage 4: Compare (2,4), (3,5) */
    mov %r11, %rbx
    cmp %r13, %rbx
    jle 13f
    mov %r13, %r11
    mov %rbx, %r13
13:
    mov %r12, %rbx
    cmp %r14, %rbx
    jle 14f
    mov %r14, %r12
    mov %rbx, %r14
14:
    /* Stage 5: Compare (1,2), (5,6) */
    mov %r10, %rbx
    cmp %r11, %rbx
    jle 15f
    mov %r11, %r10
    mov %rbx, %r11
15:
    mov %r14, %rbx
    cmp %r15, %rbx
    jle 16f
    mov %r15, %r14
    mov %rbx, %r15
16:
    /* Stage 6: Compare (3,4) */
    mov %r12, %rbx
    cmp %r13, %rbx
    jle 17f
    mov %r13, %r12
    mov %rbx, %r13
17:
    /* Store sorted elements back */
    mov %r9, (%rsi, %r8, 8)
    mov %r10, 8(%rsi, %r8, 8)
    mov %r11, 16(%rsi, %r8, 8)
    mov %r12, 24(%rsi, %r8, 8)
    mov %r13, 32(%rsi, %r8, 8)
    mov %r14, 40(%rsi, %r8, 8)
    mov %r15, 48(%rsi, %r8, 8)
    mov %rax, 56(%rsi, %r8, 8)
    
    add $1, %r8
    jmp .group_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
