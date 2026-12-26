.globl sort8
.type sort8, @function

/*
 * void sort8(long n, long *a)
 * rdi = n (number of elements)
 * rsi = a (pointer to array)
 * 
 * Sort each consecutive group of 8 longs independently
 */

sort8:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* rdi = n, rsi = a */
    xor %r8, %r8        /* r8 = group index g */
    
.loop_groups:
    cmp %r8, %rdi
    jle .done
    shl $3, %r8         /* r8 = g * 8 (byte offset for group g) */
    cmp %r8, %rdi
    jle .done
    
    /* Load 8 elements into registers */
    mov (%rsi, %r8, 1), %r9     /* a[0] */
    mov 8(%rsi, %r8, 1), %r10   /* a[1] */
    mov 16(%rsi, %r8, 1), %r11  /* a[2] */
    mov 24(%rsi, %r8, 1), %r12  /* a[3] */
    mov 32(%rsi, %r8, 1), %r13  /* a[4] */
    mov 40(%rsi, %r8, 1), %r14  /* a[5] */
    mov 48(%rsi, %r8, 1), %r15  /* a[6] */
    mov 56(%rsi, %r8, 1), %rbx  /* a[7] */
    
    /* Sort the 8 elements using a network sort */
    /* Compare and swap pairs */
    
    /* Pass 1: Compare (0,1), (2,3), (4,5), (6,7) */
    cmp %r10, %r9
    jle .p1_01_ok
    xchg %r9, %r10
.p1_01_ok:
    cmp %r12, %r11
    jle .p1_23_ok
    xchg %r11, %r12
.p1_23_ok:
    cmp %r14, %r13
    jle .p1_45_ok
    xchg %r13, %r14
.p1_45_ok:
    cmp %rbx, %r15
    jle .p1_67_ok
    xchg %r15, %rbx
.p1_67_ok:
    
    /* Pass 2: Compare (0,2), (1,3), (4,6), (5,7) */
    cmp %r11, %r9
    jle .p2_02_ok
    xchg %r9, %r11
.p2_02_ok:
    cmp %r12, %r10
    jle .p2_13_ok
    xchg %r10, %r12
.p2_13_ok:
    cmp %r14, %r13
    jle .p2_46_ok
    xchg %r13, %r14
.p2_46_ok:
    cmp %rbx, %r15
    jle .p2_57_ok
    xchg %r15, %rbx
.p2_57_ok:
    
    /* Pass 3: Compare (0,4), (1,5), (2,6), (3,7) */
    cmp %r13, %r9
    jle .p3_04_ok
    xchg %r9, %r13
.p3_04_ok:
    cmp %r14, %r10
    jle .p3_15_ok
    xchg %r10, %r14
.p3_15_ok:
    cmp %r15, %r11
    jle .p3_26_ok
    xchg %r11, %r15
.p3_26_ok:
    cmp %rbx, %r12
    jle .p3_37_ok
    xchg %r12, %rbx
.p3_37_ok:
    
    /* Pass 4: Compare (2,4), (3,5) */
    cmp %r13, %r11
    jle .p4_24_ok
    xchg %r11, %r13
.p4_24_ok:
    cmp %r14, %r12
    jle .p4_35_ok
    xchg %r12, %r14
.p4_35_ok:
    
    /* Pass 5: Compare (1,2), (5,6) */
    cmp %r11, %r10
    jle .p5_12_ok
    xchg %r10, %r11
.p5_12_ok:
    cmp %r15, %r14
    jle .p5_56_ok
    xchg %r14, %r15
.p5_56_ok:
    
    /* Pass 6: Compare (3,4) */
    cmp %r13, %r12
    jle .p6_34_ok
    xchg %r12, %r13
.p6_34_ok:
    
    /* Pass 7: Compare (5,6) */
    cmp %r15, %r14
    jle .p7_56_ok
    xchg %r14, %r15
.p7_56_ok:
    
    /* Store sorted elements back */
    mov %r9, (%rsi, %r8, 1)
    mov %r10, 8(%rsi, %r8, 1)
    mov %r11, 16(%rsi, %r8, 1)
    mov %r12, 24(%rsi, %r8, 1)
    mov %r13, 32(%rsi, %r8, 1)
    mov %r14, 40(%rsi, %r8, 1)
    mov %r15, 48(%rsi, %r8, 1)
    mov %rbx, 56(%rsi, %r8, 1)
    
    /* Move to next group */
    shr $3, %r8         /* r8 = g (convert back from byte offset) */
    inc %r8
    jmp .loop_groups
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
