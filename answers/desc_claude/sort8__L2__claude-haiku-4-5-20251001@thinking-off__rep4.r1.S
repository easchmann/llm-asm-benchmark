.globl sort8
.type sort8, @function

/*
 * void sort8(long n, long *a)
 * rdi = n (number of elements)
 * rsi = a (pointer to array)
 * 
 * Sort each consecutive group of 8 longs independently using a sorting network
 */

sort8:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    
    /* rdi = n, rsi = a */
    xor %r8, %r8        /* r8 = group index g */
    
.loop_groups:
    cmp $8, %rdi
    jl .done
    
    /* Load 8 elements into xmm registers using AVX2 */
    vmovdqu (%rsi), %ymm0       /* Load a[0..3] into ymm0 */
    vmovdqu 32(%rsi), %ymm1     /* Load a[4..7] into ymm1 */
    
    /* Use scalar registers for sorting network - more reliable */
    mov (%rsi), %rax            /* a[0] */
    mov 8(%rsi), %rbx           /* a[1] */
    mov 16(%rsi), %rcx          /* a[2] */
    mov 24(%rsi), %rdx          /* a[3] */
    mov 32(%rsi), %r8           /* a[4] */
    mov 40(%rsi), %r9           /* a[5] */
    mov 48(%rsi), %r10          /* a[6] */
    mov 56(%rsi), %r11          /* a[7] */
    
    /* Batcher's odd-even merge sort for 8 elements */
    /* Stage 1: Compare (0,1), (2,3), (4,5), (6,7) */
    cmp %rbx, %rax
    jle .s1_01
    xchg %rax, %rbx
.s1_01:
    cmp %rdx, %rcx
    jle .s1_23
    xchg %rcx, %rdx
.s1_23:
    cmp %r9, %r8
    jle .s1_45
    xchg %r8, %r9
.s1_45:
    cmp %r11, %r10
    jle .s1_67
    xchg %r10, %r11
.s1_67:
    
    /* Stage 2: Compare (0,2), (1,3), (4,6), (5,7) */
    cmp %rcx, %rax
    jle .s2_02
    xchg %rax, %rcx
.s2_02:
    cmp %rdx, %rbx
    jle .s2_13
    xchg %rbx, %rdx
.s2_13:
    cmp %r10, %r8
    jle .s2_46
    xchg %r8, %r10
.s2_46:
    cmp %r11, %r9
    jle .s2_57
    xchg %r9, %r11
.s2_57:
    
    /* Stage 3: Compare (1,2), (5,6) */
    cmp %rcx, %rbx
    jle .s3_12
    xchg %rbx, %rcx
.s3_12:
    cmp %r10, %r9
    jle .s3_56
    xchg %r9, %r10
.s3_56:
    
    /* Stage 4: Compare (0,4), (1,5), (2,6), (3,7) */
    cmp %r8, %rax
    jle .s4_04
    xchg %rax, %r8
.s4_04:
    cmp %r9, %rbx
    jle .s4_15
    xchg %rbx, %r9
.s4_15:
    cmp %r10, %rcx
    jle .s4_26
    xchg %rcx, %r10
.s4_26:
    cmp %r11, %rdx
    jle .s4_37
    xchg %rdx, %r11
.s4_37:
    
    /* Stage 5: Compare (2,4), (3,5) */
    cmp %r8, %rcx
    jle .s5_24
    xchg %rcx, %r8
.s5_24:
    cmp %r9, %rdx
    jle .s5_35
    xchg %rdx, %r9
.s5_35:
    
    /* Stage 6: Compare (1,2), (5,6) */
    cmp %rcx, %rbx
    jle .s6_12
    xchg %rbx, %rcx
.s6_12:
    cmp %r10, %r9
    jle .s6_56
    xchg %r9, %r10
.s6_56:
    
    /* Stage 7: Compare (3,4) */
    cmp %r8, %rdx
    jle .s7_34
    xchg %rdx, %r8
.s7_34:
    
    /* Stage 8: Compare (5,6) */
    cmp %r10, %r9
    jle .s8_56
    xchg %r9, %r10
.s8_56:
    
    /* Store sorted elements back */
    mov %rax, (%rsi)
    mov %rbx, 8(%rsi)
    mov %rcx, 16(%rsi)
    mov %rdx, 24(%rsi)
    mov %r8, 32(%rsi)
    mov %r9, 40(%rsi)
    mov %r10, 48(%rsi)
    mov %r11, 56(%rsi)
    
    /* Move to next group of 8 */
    add $64, %rsi
    sub $8, %rdi
    jmp .loop_groups
    
.done:
    pop %r12
    pop %rbx
    pop %rbp
    ret
