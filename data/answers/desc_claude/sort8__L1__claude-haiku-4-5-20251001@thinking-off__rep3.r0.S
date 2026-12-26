.globl sort8
.text
.align 16
sort8:
    /* rdi = n (number of elements)
       rsi = a (pointer to array) */
    
    /* Handle n <= 0 */
    test    %rdi, %rdi
    jle     .Ldone
    
    /* rax = loop counter (group index) */
    xor     %rax, %rax
    
.Lgroup_loop:
    /* Check if we've processed all groups */
    cmp     %rdi, %rax
    jge     .Ldone
    
    /* Load 8 longs into registers for sorting */
    /* We'll use xmm0-xmm3 for AVX2 operations */
    
    mov     0(%rsi, %rax, 8), %r8
    mov     8(%rsi, %rax, 8), %r9
    mov     16(%rsi, %rax, 8), %r10
    mov     24(%rsi, %rax, 8), %r11
    mov     32(%rsi, %rax, 8), %r12
    mov     40(%rsi, %rax, 8), %r13
    mov     48(%rsi, %rax, 8), %r14
    mov     56(%rsi, %rax, 8), %r15
    
    /* Network sort for 8 elements using comparators */
    /* We need to sort r8, r9, r10, r11, r12, r13, r14, r15 */
    
    /* Stage 1: Compare and swap pairs */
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
    
    /* Stage 2 */
    cmp     %r10, %r8
    jle     .L2_0
    xchg    %r8, %r10
.L2_0:
    cmp     %r11, %r9
    jle     .L2_1
    xchg    %r9, %r11
.L2_1:
    cmp     %r12, %r14
    jle     .L2_2
    xchg    %r14, %r12
.L2_2:
    cmp     %r13, %r15
    jle     .L2_3
    xchg    %r15, %r13
.L2_3:
    
    /* Stage 3 */
    cmp     %r9, %r8
    jle     .L3_0
    xchg    %r8, %r9
.L3_0:
    cmp     %r11, %r10
    jle     .L3_1
    xchg    %r10, %r11
.L3_1:
    cmp     %r13, %r12
    jle     .L3_2
    xchg    %r12, %r13
.L3_2:
    cmp     %r15, %r14
    jle     .L3_3
    xchg    %r14, %r15
.L3_3:
    
    /* Stage 4 */
    cmp     %r12, %r8
    jle     .L4_0
    xchg    %r8, %r12
.L4_0:
    cmp     %r13, %r9
    jle     .L4_1
    xchg    %r9, %r13
.L4_1:
    cmp     %r10, %r14
    jle     .L4_2
    xchg    %r14, %r10
.L4_2:
    cmp     %r11, %r15
    jle     .L4_3
    xchg    %r15, %r11
.L4_3:
    
    /* Stage 5 */
    cmp     %r10, %r8
    jle     .L5_0
    xchg    %r8, %r10
.L5_0:
    cmp     %r11, %r9
    jle     .L5_1
    xchg    %r9, %r11
.L5_1:
    cmp     %r12, %r14
    jle     .L5_2
    xchg    %r14, %r12
.L5_2:
    cmp     %r13, %r15
    jle     .L5_3
    xchg    %r15, %r13
.L5_3:
    
    /* Stage 6 */
    cmp     %r9, %r8
    jle     .L6_0
    xchg    %r8, %r9
.L6_0:
    cmp     %r11, %r10
    jle     .L6_1
    xchg    %r10, %r11
.L6_1:
    cmp     %r13, %r12
    jle     .L6_2
    xchg    %r12, %r13
.L6_2:
    cmp     %r15, %r14
    jle     .L6_3
    xchg    %r14, %r15
.L6_3:
    
    /* Store sorted values back */
    mov     %r8, 0(%rsi, %rax, 8)
    mov     %r9, 8(%rsi, %rax, 8)
    mov     %r10, 16(%rsi, %rax, 8)
    mov     %r11, 24(%rsi, %rax, 8)
    mov     %r12, 32(%rsi, %rax, 8)
    mov     %r13, 40(%rsi, %rax, 8)
    mov     %r14, 48(%rsi, %rax, 8)
    mov     %r15, 56(%rsi, %rax, 8)
    
    /* Move to next group */
    add     $8, %rax
    jmp     .Lgroup_loop
    
.Ldone:
    ret
