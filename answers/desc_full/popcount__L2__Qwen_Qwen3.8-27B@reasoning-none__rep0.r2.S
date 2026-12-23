    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      /* r12 = n */
    movq    %rsi, %r13      /* r13 = a pointer */
    movq    %rdx, %r14      /* r14 = counts pointer */

    /* r15 = n % 8 for remainder */
    movq    %r12, %r15
    andq    $7, %r15        /* r15 = n & 7 */
    subq    %r15, %r12      /* r12 = n & ~7 */

    /* Process 8 elements at a time using scalar popcnt (no AVX2 vpopcntq) */
    cmpq    $0, %r12
    je      .Lno_bulk

.Lbulk:
    /* Load and process 8 elements: 4 pairs */
    movq    0(%r13), %rax
    movq    8(%r13), %rcx
    popcnt  %rax, %rax
    popcnt  %rcx, %rcx
    movq    %rax, 0(%r14)
    movq    %rcx, 8(%r14)

    movq    16(%r13), %rax
    movq    24(%r13), %rcx
    popcnt  %rax, %rax
    popcnt  %rcx, %rcx
    movq    %rax, 16(%r14)
    movq    %rcx, 24(%r14)

    movq    32(%r13), %rax
    movq    40(%r13), %rcx
    popcnt  %rax, %rax
    popcnt  %rcx, %rcx
    movq    %rax, 32(%r14)
    movq    %rcx, 40(%r14)

    movq    48(%r13), %rax
    movq    56(%r13), %rcx
    popcnt  %rax, %rax
    popcnt  %rcx, %rcx
    movq    %rax, 48(%r14)
    movq    %rcx, 56(%r14)

    addq    $64, %r13
    addq    $64, %r14
    subq    $8, %r12
    cmpq    $0, %r12
    jne     .Lbulk

.Lno_bulk:
    /* Handle remaining r15 elements */
    testq   %r15, %r15
    jz      .Ldone

.Lrem_loop:
    movq    (%r13), %rax
    popcnt  %rax, %rax
    movq    %rax, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %r15
    jnz     .Lrem_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
