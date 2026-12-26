/*
 * popcount: count the set bits in each element of a[n]
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI:
 *   %edi = n
 *   %rsi = a
 *   %rdx = counts
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save callee-saved registers we will use
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %r12 = base of a
    movq    %rsi, %r12
    # %r13 = base of counts
    movq    %rdx, %r13
    # %r14 = i (loop counter)
    xorl    %r14d, %r14d
    # %r15 = n
    movq    %rdi, %r15

.Lloop:
    # if i >= n, exit
    cmpq    %r15, %r14
    jge     .Lend

    # load a[i]
    movq    (%r12), %rax
    # popcount
    popcntq %rax, %rax
    # store to counts[i]
    movq    %rax, (%r13)

    # advance pointers and counter
    addq    $8, %r12
    addq    $8, %r13
    incq    %r14

    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size popcount, .-popcount
