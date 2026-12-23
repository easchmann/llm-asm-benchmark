    .globl sort8
    .type sort8, @function

.macro cswap r1, r2
    cmpq \r1, \r2
    movq r12, \r1
    cmovlq r12, \r2
    cmovgq \r1, \r2
    movq \r2, r12
.endm

sort8:
    pushq %r13
    movq %rdi, %rax
    shlq $3, %rax
    addq %rax, %rdi            /* rdi = rsi + n*8 (end pointer) */

.Lloop:
    movq (%rsi), %rax
    movq 8(%rsi), %rcx
    movq 16(%rsi), %rdx
    movq 24(%rsi), %r8
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %r13

    /* Bitonic sort network for 8 elements (22 comparators) */
    /* Step 1a: sort [0,1,2,3] ascending */
    cswap %rax, %rcx           /* (0,1) */
    cswap %rdx, %r8            /* (2,3) */
    cswap %rax, %rdx           /* (0,2) */
    cswap %rcx, %r8            /* (1,3) */
    cswap %rcx, %rdx           /* (1,2) */

    /* Step 1b: sort [4,5,6,7] descending */
    cswap %r11, %r13           /* (6,7) */
    cswap %r9, %r10            /* (4,5) */
    cswap %r10, %r13           /* (5,7) */
    cswap %r9, %r11            /* (4,6) */
    cswap %r10, %r11           /* (5,6) */

    /* Step 2a: bitonic merge, distance 4 */
    cswap %rax, %r9            /* (0,4) */
    cswap %rcx, %r10           /* (1,5) */
    cswap %rdx, %r11           /* (2,6) */
    cswap %r8, %r13            /* (3,7) */

    /* Step 2b: bitonic merge, distance 2 */
    cswap %rax, %rdx           /* (0,2) */
    cswap %rcx, %r8            /* (1,3) */
    cswap %r9, %r11            /* (4,6) */
    cswap %r10, %r13           /* (5,7) */

    /* Step 2c: bitonic merge, distance 1 */
    cswap %rax, %rcx           /* (0,1) */
    cswap %rdx, %r8            /* (2,3) */
    cswap %r9, %r10            /* (4,5) */
    cswap %r11, %r13           /* (6,7) */

    movq %rax, (%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8, 24(%rsi)
    movq %r9, 32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %r13, 56(%rsi)

    addq $64, %rsi
    cmpq %rsi, %rdi
    jne .Lloop
    popq %r13
    ret

.size sort8, .-sort8
