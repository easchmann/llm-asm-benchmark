/* sort8: sort each consecutive group of 8 long elements in ascending order */
    .text
    .globl sort8
sort8:
    /* Save callee-saved registers we will use */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* rdi = n, rsi = a (pointer) */
    mov %rdi, %rcx          /* rcx = n */
    shr $3, %rcx            /* rcx = n / 8  (number of 8‑element blocks) */
    test %rcx, %rcx
    jz .Ldone               /* if n==0, skip (should not happen for positive n) */

.Lloop:
    /* Load 8 longs from a[] into r8‑r15 */
    mov 0(%rsi), %r8
    mov 8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    /* Sorting network for 8 elements (signed compare) using cmovg */
    /* (0,1) */
    mov %r8, %rax
    cmp %r9, %r8
    cmovg %r9, %r8
    cmovg %rax, %r9

    /* (2,3) */
    mov %r10, %rax
    cmp %r11, %r10
    cmovg %r11, %r10
    cmovg %rax, %r11

    /* (4,5) */
    mov %r12, %rax
    cmp %r13, %r12
    cmovg %r13, %r12
    cmovg %rax, %r13

    /* (6,7) */
    mov %r14, %rax
    cmp %r15, %r14
    cmovg %r15, %r14
    cmovg %rax, %r15

    /* (0,2) */
    mov %r8, %rax
    cmp %r10, %r8
    cmovg %r10, %r8
    cmovg %rax, %r10

    /* (1,3) */
    mov %r9, %rax
    cmp %r11, %r9
    cmovg %r11, %r9
    cmovg %rax, %r11

    /* (4,6) */
    mov %r12, %rax
    cmp %r14, %r12
    cmovg %r14, %r12
    cmovg %rax, %r14

    /* (5,7) */
    mov %r13, %rax
    cmp %r15, %r13
    cmovg %r15, %r13
    cmovg %rax, %r15

    /* (0,4) */
    mov %r8, %rax
    cmp %r12, %r8
    cmovg %r12, %r8
    cmovg %rax, %r12

    /* (1,5) */
    mov %r9, %rax
    cmp %r13, %r9
    cmovg %r13, %r9
    cmovg %rax, %r13

    /* (2,6) */
    mov %r10, %rax
    cmp %r14, %r10
    cmovg %r14, %r10
    cmovg %rax, %r14

    /* (3,7) */
    mov %r11, %rax
    cmp %r15, %r11
    cmovg %r15, %r11
    cmovg %rax, %r15

    /* (1,2) */
    mov %r9, %rax
    cmp %r10, %r9
    cmovg %r10, %r9
    cmovg %rax, %r10

    /* (5,6) */
    mov %r13, %rax
    cmp %r14, %r13
    cmovg %r14, %r13
    cmovg %rax, %r14

    /* (1,4) */
    mov %r9, %rax
    cmp %r12, %r9
    cmovg %r12, %r9
    cmovg %rax, %r12

    /* (3,6) */
    mov %r11, %rax
    cmp %r14, %r11
    cmovg %r14, %r11
    cmovg %rax, %r14

    /* (2,5) */
    mov %r10, %rax
    cmp %r13, %r10
    cmovg %r13, %r10
    cmovg %rax, %r13

    /* (3,4) */
    mov %r11, %rax
    cmp %r12, %r11
    cmovg %r12, %r11
    cmovg %rax, %r12

    /* Store sorted block back */
    mov %r8, 0(%rsi)
    mov %r9, 8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    /* Advance to next block */
    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Ldone:
    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
