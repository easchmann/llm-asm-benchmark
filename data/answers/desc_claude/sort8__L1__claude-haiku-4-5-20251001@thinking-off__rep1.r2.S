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
    
    /* Calculate base offset for group: group_index * 64 (8 elements * 8 bytes) */
    mov %r8, %r9
    shl $6, %r9             /* r9 = group_index * 64 */
    
    /* Load 8 elements into registers */
    mov (%rsi, %r9), %r10       /* a[0] */
    mov 8(%rsi, %r9), %r11      /* a[1] */
    mov 16(%rsi, %r9), %r12     /* a[2] */
    mov 24(%rsi, %r9), %r13     /* a[3] */
    mov 32(%rsi, %r9), %r14     /* a[4] */
    mov 40(%rsi, %r9), %r15     /* a[5] */
    mov 48(%rsi, %r9), %rax     /* a[6] */
    mov 56(%rsi, %r9), %rbx     /* a[7] */
    
    /* Sort 8 elements using bitonic sort network */
    /* Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7) */
    cmp %r11, %r10
    jle 1f
    xchg %r10, %r11
1:
    cmp %r13, %r12
    jle 2f
    xchg %r12, %r13
2:
    cmp %r15, %r14
    jle 3f
    xchg %r14, %r15
3:
    cmp %rbx, %rax
    jle 4f
    xchg %rax, %rbx
4:
    /* Stage 2: Compare (0,2), (1,3), (4,6), (5,7) */
    cmp %r12, %r10
    jle 5f
    xchg %r10, %r12
5:
    cmp %r13, %r11
    jle 6f
    xchg %r11, %r13
6:
    cmp %rax, %r14
    jle 7f
    xchg %r14, %rax
7:
    cmp %rbx, %r15
    jle 8f
    xchg %r15, %rbx
8:
    /* Stage 3: Compare (0,4), (1,5), (2,6), (3,7) */
    cmp %r14, %r10
    jle 9f
    xchg %r10, %r14
9:
    cmp %r15, %r11
    jle 10f
    xchg %r11, %r15
10:
    cmp %rax, %r12
    jle 11f
    xchg %r12, %rax
11:
    cmp %rbx, %r13
    jle 12f
    xchg %r13, %rbx
12:
    /* Stage 4: Compare (2,4), (3,5) */
    cmp %r14, %r12
    jle 13f
    xchg %r12, %r14
13:
    cmp %r15, %r13
    jle 14f
    xchg %r13, %r15
14:
    /* Stage 5: Compare (1,2), (5,6) */
    cmp %r12, %r11
    jle 15f
    xchg %r11, %r12
15:
    cmp %rax, %r15
    jle 16f
    xchg %r15, %rax
16:
    /* Stage 6: Compare (3,4) */
    cmp %r14, %r13
    jle 17f
    xchg %r13, %r14
17:
    /* Store sorted elements back */
    mov %r10, (%rsi, %r9)
    mov %r11, 8(%rsi, %r9)
    mov %r12, 16(%rsi, %r9)
    mov %r13, 24(%rsi, %r9)
    mov %r14, 32(%rsi, %r9)
    mov %r15, 40(%rsi, %r9)
    mov %rax, 48(%rsi, %r9)
    mov %rbx, 56(%rsi, %r9)
    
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
