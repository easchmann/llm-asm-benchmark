/* sort8: sort each consecutive group of 8 long integers in ascending order */
    .text
    .globl sort8
    .type sort8, @function

/* Macro: compare-exchange two registers (signed 64-bit) */
    .macro cmp_exch a, b
    cmpq %\b, %\a
    jle 1f
    xchg %\a, %\b
1:
    .endm

sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx        /* rcx = n */
    testq %rcx, %rcx
    jz .Lend

.Lloop:
    /* Load 8 elements into r8..r15 */
    movq (%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    /* 28 compare-exchange operations (full bubble/insertion order) */
    cmp_exch r8, r9
    cmp_exch r8, r10
    cmp_exch r8, r11
    cmp_exch r8, r12
    cmp_exch r8, r13
    cmp_exch r8, r14
    cmp_exch r8, r15

    cmp_exch r9, r10
    cmp_exch r9, r11
    cmp_exch r9, r12
    cmp_exch r9, r13
    cmp_exch r9, r14
    cmp_exch r9, r15

    cmp_exch r10, r11
    cmp_exch r10, r12
    cmp_exch r10, r13
    cmp_exch r10, r14
    cmp_exch r10, r15

    cmp_exch r11, r12
    cmp_exch r11, r13
    cmp_exch r11, r14
    cmp_exch r11, r15

    cmp_exch r12, r13
    cmp_exch r12, r14
    cmp_exch r12, r15

    cmp_exch r13, r14
    cmp_exch r13, r15

    cmp_exch r14, r15

    /* Store sorted results back */
    movq %r8, (%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi         /* advance pointer by 8 longs */
    subq $8, %rcx
    jnz .Lloop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

    .size sort8, .-sort8
