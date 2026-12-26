.globl sort8
.text
.align 16
sort8:
    /* rdi = n (number of elements)
       rsi = a (pointer to array) */
    
    /* Save callee-saved registers we'll use */
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    /* Handle n <= 0 */
    test    %rdi, %rdi
    jle     .Ldone
    
    /* rcx = number of groups (n / 8) */
    mov     %rdi, %rcx
    shr     $3, %rcx
    
    /* rax = group counter */
    xor     %rax, %rax
    
.Lgroup_loop:
    /* Check if we've processed all groups */
    cmp     %rcx, %rax
    jge     .Ldone
    
    /* Calculate byte offset for this group: rax * 64 */
    mov     %rax, %rdx
    shl     $6, %rdx
    
    /* Load 8 longs into registers for sorting */
    mov     0(%rsi, %rdx), %r8
    mov     8(%rsi, %rdx), %r9
    mov     16(%rsi, %rdx), %r10
    mov     24(%rsi, %rdx), %r11
    mov     32(%rsi, %rdx), %r12
    mov     40(%rsi, %rdx), %r13
    mov     48(%rsi, %rdx), %r14
    mov     56(%rsi, %rdx), %r15
    
    /* Bitonic sorting network for 8 elements */
    /* Stage 1: 4 comparators at distance 1 */
    cmp     %r9, %r8
    jle     .L1_0
    xchg    %r8, %r9
.L1_0:
    cmp     %r11, %r10
    jle     .L1_1
    xchg    %r10, %r11
.L1_1:
    cmp     %r13, %r12
    jle     .L1_2
    xchg    %r12, %r13
.L1_2:
    cmp     %r15, %r14
    jle     .L1_3
    xchg    %r14, %r15
.L1_3:
    
    /* Stage 2: 2 comparators at distance 2 + 2 at distance 1 */
    cmp     %r11, %r8
    jle     .L2_0
    xchg    %r8, %r11
.L2_0:
    cmp     %r10, %r9
    jle     .L2_1
    xchg    %r9, %r10
.L2_1:
    cmp     %r15, %r12
    jle     .L2_2
    xchg    %r12, %r15
.L2_2:
    cmp     %r14, %r13
    jle     .L2_3
    xchg    %r13, %r14
.L2_3:
    
    cmp     %r9, %r8
    jle     .L2_4
    xchg    %r8, %r9
.L2_4:
    cmp     %r11, %r10
    jle     .L2_5
    xchg    %r10, %r11
.L2_5:
    cmp     %r13, %r12
    jle     .L2_6
    xchg    %r12, %r13
.L2_6:
    cmp     %r15, %r14
    jle     .L2_7
    xchg    %r14, %r15
.L2_7:
    
    /* Stage 3: 1 comparator at distance 4 + 2 at distance 2 + 2 at distance 1 */
    cmp     %r15, %r8
    jle     .L3_0
    xchg    %r8, %r15
.L3_0:
    cmp     %r14, %r9
    jle     .L3_1
    xchg    %r9, %r14
.L3_1:
    cmp     %r13, %r10
    jle     .L3_2
    xchg    %r10, %r13
.L3_2:
    cmp     %r12, %r11
    jle     .L3_3
    xchg    %r11, %r12
.L3_3:
    
    cmp     %r11, %r8
    jle     .L3_4
    xchg    %r8, %r11
.L3_4:
    cmp     %r10, %r9
    jle     .L3_5
    xchg    %r9, %r10
.L3_5:
    cmp     %r15, %r12
    jle     .L3_6
    xchg    %r12, %r15
.L3_6:
    cmp     %r14, %r13
    jle     .L3_7
    xchg    %r13, %r14
.L3_7:
    
    cmp     %r9, %r8
    jle     .L3_8
    xchg    %r8, %r9
.L3_8:
    cmp     %r11, %r10
    jle     .L3_9
    xchg    %r10, %r11
.L3_9:
    cmp     %r13, %r12
    jle     .L3_10
    xchg    %r12, %r13
.L3_10:
    cmp     %r15, %r14
    jle     .L3_11
    xchg    %r14, %r15
.L3_11:
    
    /* Store sorted values back */
    mov     %r8, 0(%rsi, %rdx)
    mov     %r9, 8(%rsi, %rdx)
    mov     %r10, 16(%rsi, %rdx)
    mov     %r11, 24(%rsi, %rdx)
    mov     %r12, 32(%rsi, %rdx)
    mov     %r13, 40(%rsi, %rdx)
    mov     %r14, 48(%rsi, %rdx)
    mov     %r15, 56(%rsi, %rdx)
    
    /* Move to next group */
    add     $1, %rax
    jmp     .Lgroup_loop
    
.Ldone:
    /* Restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
