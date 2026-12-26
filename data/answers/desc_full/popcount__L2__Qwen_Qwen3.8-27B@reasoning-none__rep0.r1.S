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

    /* Bulk: process 8 elements at a time using AVX2 vpopcntq */
    cmpq    $0, %r12
    je      .Lno_bulk

.Lbulk:
    /* Load 4 uint64 = 32 bytes from r13 into ymm0 */
    vmovdqu 0(%r13), %ymm0
    /* Load next 4 uint64 = 32 bytes from r13+32 into ymm1 */
    vmovdqu 32(%r13), %ymm1

    vpopcntq %ymm0, %ymm0
    vpopcntq %ymm1, %ymm1

    /* Store results: each ymm holds 4 64-bit counts */
    vmovdqu %ymm0, 0(%r14)
    vmovdqu %ymm1, 32(%r14)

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
    popcntq %rax, %rax
    movq    %rax, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %r15
    jnz     .Lrem_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
