.code64
.text
.globl histogram
.type histogram, @function

histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers */
    movq %rdi, %r12     /* r12 = n */
    movq %rsi, %r13     /* r13 = data pointer */
    movq %rcx, %r14     /* r14 = hist pointer */

    /* Zero out hist: nbins qwords */
    movq %rdx, %rcx
    movq %r14, %rdi
    xorl %eax, %eax
    rep stosq

    /* Split n into groups-of-4 and remainder */
    movq %r12, %r15
    andq $3, %r15       /* r15 = n mod 4 */
    subq %r15, %r12     /* r12 = n & ~3 */

    /* Main loop: process 4 elements per iteration */
.Lmain_loop:
    testq %r12, %r12
    jz .Ltail

    /* Load 4 data values */
    movq (%r13), %rax
    movq 8(%r13), %rbx
    movq 16(%r13), %r8
    movq 24(%r13), %r9

    /* hist[data[i]]++ for each */
    movq (%r14, %rax, 8), %r10
    incq %r10
    movq %r10, (%r14, %rax, 8)

    movq (%r14, %rbx, 8), %r10
    incq %r10
    movq %r10, (%r14, %rbx, 8)

    movq (%r14, %r8, 8), %r10
    incq %r10
    movq %r10, (%r14, %r8, 8)

    movq (%r14, %r9, 8), %r10
    incq %r10
    movq %r10, (%r14, %r9, 8)

    addq $32, %r13
    subq $4, %r12
    jmp .Lmain_loop

    /* Handle remaining 0-3 elements */
.Ltail:
    testq %r15, %r15
    jz .Ldone

    movq (%r13), %rax
    movq (%r14, %rax, 8), %r10
    incq %r10
    movq %r10, (%r14, %rax, 8)
    addq $8, %r13
    decq %r15
    jmp .Ltail

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size histogram, .-histogram
