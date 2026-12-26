/* call-id: 082065 */
.globl sort8
.type sort8, @function

sort8:
    /* rdi = n, rsi = a */
    xorq %rax, %rax          /* group index counter (byte offset base) */
    testq %rdi, %rdi
    jle  .Ldone

    xorq %r8, %r8            /* r8 = current group base offset in bytes */
    movq %rdi, %r9           /* r9 = n */
    /* number of groups = n/8 ; loop while r8 < n*8 (bytes) i.e. each group covers 8 elements = 64 bytes */
.Lgroup_loop:
    cmpq %r9, %r8
    jge  .Ldone

    /* load 8 elements from a + r8*8  (r8 is element index of group start) */
    leaq (%rsi,%r8,8), %rcx   /* rcx = pointer to group start */

    movq 0(%rcx), %r10
    movq 8(%rcx), %r11
    movq 16(%rcx), %r12
    movq 24(%rcx), %r13
    movq 32(%rcx), %r14
    movq 40(%rcx), %r15
    movq 48(%rcx), %rax
    movq 56(%rcx), %rdx

    /* Batcher's 8-element sorting network, 19 compare-swaps.
       Elements: r10,r11,r12,r13,r14,r15,rax,rdx  = v0..v7 */

    /* Macro-like sequence using a temp register (rbx, rbp as scratch) */
    /* We need extra scratch regs; use rbx and rbp (save/restore) */
    pushq %rbx
    pushq %rbp

    /* CSWAP(a,b): if a>b swap a,b -- implemented with cmov */
    /* pair (0,1) */
    movq %r10, %rbx
    cmpq %r11, %rbx
    movq %r10, %rbp
    cmovg %r11, %r10
    cmovg %rbp, %r11

    /* pair (2,3) */
    movq %r12, %rbx
    cmpq %r13, %rbx
    movq %r12, %rbp
    cmovg %r13, %r12
    cmovg %rbp, %r13

    /* pair (4,5) */
    movq %r14, %rbx
    cmpq %r15, %rbx
    movq %r14, %rbp
    cmovg %r15, %r14
    cmovg %rbp, %r15

    /* pair (6,7) */
    movq %rax, %rbx
    cmpq %rdx, %rbx
    movq %rax, %rbp
    cmovg %rdx, %rax
    cmovg %rbp, %rdx

    /* pair (0,2) */
    movq %r10, %rbx
    cmpq %r12, %rbx
    movq %r10, %rbp
    cmovg %r12, %r10
    cmovg %rbp, %r12

    /* pair (1,3) */
    movq %r11, %rbx
    cmpq %r13, %rbx
    movq %r11, %rbp
    cmovg %r13, %r11
    cmovg %rbp, %r13

    /* pair (4,6) */
    movq %r14, %rbx
    cmpq %rax, %rbx
    movq %r14, %rbp
    cmovg %rax, %r14
    cmovg %rbp, %rax

    /* pair (5,7) */
    movq %r15, %rbx
    cmpq %rdx, %rbx
    movq %r15, %rbp
    cmovg %rdx, %r15
    cmovg %rbp, %rdx

    /* pair (1,2) */
    movq %r11, %rbx
    cmpq %r12, %rbx
    movq %r11, %rbp
    cmovg %r12, %r11
    cmovg %rbp, %r12

    /* pair (5,6) */
    movq %r15, %rbx
    cmpq %rax, %rbx
    movq %r15, %rbp
    cmovg %rax, %r15
    cmovg %rbp, %rax

    /* pair (0,4) */
    movq %r10, %rbx
    cmpq %r14, %rbx
    movq %r10, %rbp
    cmovg %r14, %r10
    cmovg %rbp, %r14

    /* pair (1,5) */
    movq %r11, %rbx
    cmpq %r15, %rbx
    movq %r11, %rbp
    cmovg %r15, %r11
    cmovg %rbp, %r15

    /* pair (2,6) */
    movq %r12, %rbx
    cmpq %rax, %rbx
    movq %r12, %rbp
    cmovg %rax, %r12
    cmovg %rbp, %rax

    /* pair (3,7) */
    movq %r13, %rbx
    cmpq %rdx, %rbx
    movq %r13, %rbp
    cmovg %rdx, %r13
    cmovg %rbp, %rdx

    /* pair (2,4) */
    movq %r12, %rbx
    cmpq %r14, %rbx
    movq %r12, %rbp
    cmovg %r14, %r12
    cmovg %rbp, %r14

    /* pair (3,5) */
    movq %r13, %rbx
    cmpq %r15, %rbx
    movq %r13, %rbp
    cmovg %r15, %r13
    cmovg %rbp, %r15

    /* pair (1,4) */
    movq %r11, %rbx
    cmpq %r14, %rbx
    movq %r11, %rbp
    cmovg %r14, %r11
    cmovg %rbp, %r14

    /* pair (3,6) */
    movq %r13, %rbx
    cmpq %rax, %rbx
    movq %r13, %rbp
    cmovg %rax, %r13
    cmovg %rbp, %rax

    /* pair (3,4) */
    movq %r13, %rbx
    cmpq %r14, %rbx
    movq %r13, %rbp
    cmovg %r14, %r13
    cmovg %rbp, %r14

    popq %rbp
    popq %rbx

    /* store results back: order is v0..v7 = r10,r11,r12,r13,r14,r15,rax,rdx */
    movq %r10, 0(%rcx)
    movq %r11, 8(%rcx)
    movq %r12, 16(%rcx)
    movq %r13, 24(%rcx)
    movq %r14, 32(%rcx)
    movq %r15, 40(%rcx)
    movq %rax, 48(%rcx)
    movq %rdx, 56(%rcx)

    addq $8, %r8
    jmp .Lgroup_loop

.Ldone:
    ret

.size sort8, .-sort8
