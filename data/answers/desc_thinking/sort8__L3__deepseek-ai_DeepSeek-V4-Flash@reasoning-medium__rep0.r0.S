/* sort8: sort each group of 8 long elements in ascending order */
    .text
    .globl sort8
    .type sort8, @function

/* macro: compare-and-swap if reg1 > reg2 (signed) */
.macro CMP_SWAP reg1, reg2, tmp1, tmp2
    movq \reg1, \tmp1
    movq \reg2, \tmp2
    cmpq \reg2, \reg1
    cmovgq \tmp2, \reg1
    cmovgq \tmp1, \reg2
.endm

sort8:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    /* r12 = number of 8-element groups = n >> 3 */
    movq %rdi, %r12
    shrq $3, %r12

    /* rbx = pointer to array a */
    movq %rsi, %rbx

    testq %r12, %r12
    jz .Ldone

.Lloop:
    /* load 8 longs into registers */
    movq 0(%rbx), %rax   /* 0 */
    movq 8(%rbx), %rcx   /* 1 */
    movq 16(%rbx), %rdx  /* 2 */
    movq 24(%rbx), %rdi  /* 3 */
    movq 32(%rbx), %r8   /* 4 */
    movq 40(%rbx), %r9   /* 5 */
    movq 48(%rbx), %r10  /* 6 */
    movq 56(%rbx), %r11  /* 7 */

    /* selection‑sort network: all pairs (i,j) with i < j */
    CMP_SWAP %rax, %rcx, %r13, %r14   /* (0,1) */
    CMP_SWAP %rax, %rdx, %r13, %r14   /* (0,2) */
    CMP_SWAP %rax, %rdi, %r13, %r14   /* (0,3) */
    CMP_SWAP %rax, %r8, %r13, %r14    /* (0,4) */
    CMP_SWAP %rax, %r9, %r13, %r14    /* (0,5) */
    CMP_SWAP %rax, %r10, %r13, %r14   /* (0,6) */
    CMP_SWAP %rax, %r11, %r13, %r14   /* (0,7) */

    CMP_SWAP %rcx, %rdx, %r13, %r14   /* (1,2) */
    CMP_SWAP %rcx, %rdi, %r13, %r14   /* (1,3) */
    CMP_SWAP %rcx, %r8, %r13, %r14    /* (1,4) */
    CMP_SWAP %rcx, %r9, %r13, %r14    /* (1,5) */
    CMP_SWAP %rcx, %r10, %r13, %r14   /* (1,6) */
    CMP_SWAP %rcx, %r11, %r13, %r14   /* (1,7) */

    CMP_SWAP %rdx, %rdi, %r13, %r14   /* (2,3) */
    CMP_SWAP %rdx, %r8, %r13, %r14    /* (2,4) */
    CMP_SWAP %rdx, %r9, %r13, %r14    /* (2,5) */
    CMP_SWAP %rdx, %r10, %r13, %r14   /* (2,6) */
    CMP_SWAP %rdx, %r11, %r13, %r14   /* (2,7) */

    CMP_SWAP %rdi, %r8, %r13, %r14    /* (3,4) */
    CMP_SWAP %rdi, %r9, %r13, %r14    /* (3,5) */
    CMP_SWAP %rdi, %r10, %r13, %r14   /* (3,6) */
    CMP_SWAP %rdi, %r11, %r13, %r14   /* (3,7) */

    CMP_SWAP %r8, %r9, %r13, %r14     /* (4,5) */
    CMP_SWAP %r8, %r10, %r13, %r14    /* (4,6) */
    CMP_SWAP %r8, %r11, %r13, %r14    /* (4,7) */

    CMP_SWAP %r9, %r10, %r13, %r14    /* (5,6) */
    CMP_SWAP %r9, %r11, %r13, %r14    /* (5,7) */

    CMP_SWAP %r10, %r11, %r13, %r14   /* (6,7) */

    /* store sorted values back */
    movq %rax, 0(%rbx)
    movq %rcx, 8(%rbx)
    movq %rdx, 16(%rbx)
    movq %rdi, 24(%rbx)
    movq %r8, 32(%rbx)
    movq %r9, 40(%rbx)
    movq %r10, 48(%rbx)
    movq %r11, 56(%rbx)

    /* advance to next group */
    addq $64, %rbx
    decq %r12
    jnz .Lloop

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size sort8, .-sort8
