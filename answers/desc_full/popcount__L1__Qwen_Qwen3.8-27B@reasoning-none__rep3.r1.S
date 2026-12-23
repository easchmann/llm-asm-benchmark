/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save n since we need it for the loop
    movq  %rdi, %r9           # r9 = n (preserve)
    testq %rdi, %rdi
    jz  .Ldone

    xorq  %rcx, %rcx          # rcx = i = 0
    movq  %rsi, %rax          # rax = &a[i]
    movq  %rdx, %r8           # r8 = &counts[i]

.Lloop:
    movq  (%rax), %rdi        # load a[i]
    popcntq %rdi, %rdi        # popcount
    movq  %rdi, (%r8)         # store counts[i]
    addq  $8, %rax            # advance a pointer
    addq  $8, %r8             # advance counts pointer
    incq  %rcx                # i++
    cmpq  %r9, %rcx           # compare i with n
    jl  .Lloop                # if i < n, continue

.Ldone:
    ret

    .size popcount, .-popcount
