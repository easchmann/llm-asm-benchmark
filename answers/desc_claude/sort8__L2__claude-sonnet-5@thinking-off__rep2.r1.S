.text
.globl sort8

/*
 * void sort8(long n, long *a)
 * rdi = n, rsi = a
 *
 * Sorts each consecutive group of 8 longs in place.
 * Uses Batcher's odd-even mergesort network (19 compare-exchanges)
 * on 8 elements held in registers, with scratch registers.
 */

sort8:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    /* n is a positive multiple of 8; number of groups = n/8 */
    movq    %rdi, %rax
    shrq    $3, %rax          /* rax = n/8 = number of groups */
    testq   %rax, %rax
    jz      .Ldone

    movq    %rax, %r11        /* r11 = loop counter (groups remaining) */
    movq    %rsi, %r10        /* r10 = pointer to current group */

.Lloop:
    /* load 8 elements */
    movq    0(%r10), %r8
    movq    8(%r10), %r9
    movq    16(%r10), %rax
    movq    24(%r10), %rbx
    movq    32(%r10), %rcx
    movq    40(%r10), %rdx
    movq    48(%r10), %rbp
    movq    56(%r10), %rsi

    /* r8=a0,r9=a1,rax=a2,rbx=a3,rcx=a4,rdx=a5,rbp=a6,rsi=a7 */
    /* scratch: r12, r13, r14 */

    /* CE(a0,a1) */
    movq    %r8, %r12
    cmpq    %r9, %r12
    movq    %r8, %r13
    cmovg   %r9, %r8
    cmovg   %r13, %r9

    /* CE(a2,a3) */
    movq    %rax, %r12
    cmpq    %rbx, %r12
    movq    %rax, %r13
    cmovg   %rbx, %rax
    cmovg   %r13, %rbx

    /* CE(a4,a5) */
    movq    %rcx, %r12
    cmpq    %rdx, %r12
    movq    %rcx, %r13
    cmovg   %rdx, %rcx
    cmovg   %r13, %rdx

    /* CE(a6,a7) */
    movq    %rbp, %r12
    cmpq    %rsi, %r12
    movq    %rbp, %r13
    cmovg   %rsi, %rbp
    cmovg   %r13, %rsi

    /* CE(a0,a2) */
    movq    %r8, %r12
    cmpq    %rax, %r12
    movq    %r8, %r13
    cmovg   %rax, %r8
    cmovg   %r13, %rax

    /* CE(a1,a3) */
    movq    %r9, %r12
    cmpq    %rbx, %r12
    movq    %r9, %r13
    cmovg   %rbx, %r9
    cmovg   %r13, %rbx

    /* CE(a4,a6) */
    movq    %rcx, %r12
    cmpq    %rbp, %r12
    movq    %rcx, %r13
    cmovg   %rbp, %rcx
    cmovg   %r13, %rbp

    /* CE(a5,a7) */
    movq    %rdx, %r12
    cmpq    %rsi, %r12
    movq    %rdx, %r13
    cmovg   %rsi, %rdx
    cmovg   %r13, %rsi

    /* CE(a1,a2) */
    movq    %r9, %r12
    cmpq    %rax, %r12
    movq    %r9, %r13
    cmovg   %rax, %r9
    cmovg   %r13, %rax

    /* CE(a5,a6) */
    movq    %rdx, %r12
    cmpq    %rbp, %r12
    movq    %rdx, %r13
    cmovg   %rbp, %rdx
    cmovg   %r13, %rbp

    /* CE(a0,a4) */
    movq    %r8, %r12
    cmpq    %rcx, %r12
    movq    %r8, %r13
    cmovg   %rcx, %r8
    cmovg   %r13, %rcx

    /* CE(a1,a5) */
    movq    %r9, %r12
    cmpq    %rdx, %r12
    movq    %r9, %r13
    cmovg   %rdx, %r9
    cmovg   %r13, %rdx

    /* CE(a2,a6) */
    movq    %rax, %r12
    cmpq    %rbp, %r12
    movq    %rax, %r13
    cmovg   %rbp, %rax
    cmovg   %r13, %rbp

    /* CE(a3,a7) */
    movq    %rbx, %r12
    cmpq    %rsi, %r12
    movq    %rbx, %r13
    cmovg   %rsi, %rbx
    cmovg   %r13, %rsi

    /* CE(a2,a4) */
    movq    %rax, %r12
    cmpq    %rcx, %r12
    movq    %rax, %r13
    cmovg   %rcx, %rax
    cmovg   %r13, %rcx

    /* CE(a3,a5) */
    movq    %rbx, %r12
    cmpq    %rdx, %r12
    movq    %rbx, %r13
    cmovg   %rdx, %rbx
    cmovg   %r13, %rdx

    /* CE(a1,a2) */
    movq    %r9, %r12
    cmpq    %rax, %r12
    movq    %r9, %r13
    cmovg   %rax, %r9
    cmovg   %r13, %rax

    /* CE(a3,a4) */
    movq    %rbx, %r12
    cmpq    %rcx, %r12
    movq    %rbx, %r13
    cmovg   %rcx, %rbx
    cmovg   %r13, %rcx

    /* CE(a5,a6) */
    movq    %rdx, %r12
    cmpq    %rbp, %r12
    movq    %rdx, %r13
    cmovg   %rbp, %rdx
    cmovg   %r13, %rbp

    /* store results back */
    movq    %r8, 0(%r10)
    movq    %r9, 8(%r10)
    movq    %rax, 16(%r10)
    movq    %rbx, 24(%r10)
    movq    %rcx, 32(%r10)
    movq    %rdx, 40(%r10)
    movq    %rbp, 48(%r10)
    movq    %rsi, 56(%r10)

    addq    $64, %r10
    decq    %r11
    jnz     .Lloop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
