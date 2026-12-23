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

    /* Bulk: process 8 elements at a time using 2 ymm (vpopcntq works on ymm: 4 lanes each) */
    cmpq    $0, %r12
    je      .Lno_bulk

.Lbulk:
    /* Load 8 uint64 = 64 bytes from r13 into two ymm regs */
    vmovdqu %r13, %ymm0        /* 32 bytes: a[0..3] */
    vmovdqu 32(%r13), %ymm1    /* 32 bytes: a[4..7] */

    vpopcntq %ymm0, %ymm0
    vpopcntq %ymm1, %ymm1

    /* Store results: each lane is a 64-bit value with popcount in low bits.
       We need to store them as 64-bit values. vpopcntq produces 64-bit counts per lane.
       So we can store the ymm registers directly as 4x uint64 each. */
    vmovdqu %ymm0, (%r14)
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

.Lremainder:
    movq    (%r13), %rax
    lzcntq  %rax, %rax      /* Actually lzcnt is leading zeros, not popcount. Use tzcnt? No. */
    /* Use a popcount approach: for a single 64-bit value, we can use: */
    /* movq (%r13), %rax */
    /* Then use a software popcount or the POPCNT instruction (SSE4a/BMI1). */
    /* POPCNT is available on most x86-64 with SSE4.1+ era CPUs. Let's use it. */
    /* Actually, POPCNT is part of POPCNT instruction (not AVX). It's widely available. */
    /* Let me use POPCNT. */
    
    /* Rewrite remainder loop: */
.Lrem_loop:
    movq    (%r13), %rax
    popcntq %rax, %rax       /* popcount of %rax into %rax */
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
