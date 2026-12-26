/* popcount - x86-64 AT&T syntax, System V calling convention */
/* void popcount(long n, const unsigned long *a, long *counts) */

.text
.globl popcount
.type popcount, @function

popcount:
    /* Arguments: %rdi = n, %rsi = a, %rdx = counts */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14      /* r14 = n (loop count) */
    movq    %rsi, %r12      /* r12 = a pointer */
    movq    %rdx, %r13      /* r13 = counts pointer */

    /* Main loop: process 4 elements at a time while n >= 4 */
.Lmain_loop:
    cmpq    $4, %r14
    jl      .Ltail_loop

    /* Process 4 elements */
    movq    (%r12), %rcx
    popcntq %rcx, %rcx
    movq    %rcx, (%r13)

    movq    8(%r12), %rcx
    popcntq %rcx, %rcx
    movq    %rcx, 8(%r13)

    movq    16(%r12), %rcx
    popcntq %rcx, %rcx
    movq    %rcx, 16(%r13)

    movq    24(%r12), %rcx
    popcntq %rcx, %rcx
    movq    %rcx, 24(%r13)

    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14
    jmp     .Lmain_loop

.Ltail_loop:
    testq   %r14, %r14
    je      .Lend

    movq    (%r12), %rcx
    popcntq %rcx, %rcx
    movq    %rcx, (%r13)

    addq    $8, %r12
    addq    $8, %r13
    subq    $1, %r14
    jmp     .Ltail_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size popcount, .-popcount
