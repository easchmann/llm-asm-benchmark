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
    # Check if n is 0 (though problem says n >= 1)
    testq %rdi, %rdi
    jz  .Ldone

    # Set up loop
    # We'll process elements one by one using POPCNT
    # This is the simplest and most portable approach with POPCNT
    movq  %rdi, %rcx          # rcx = i = 0 (counter)
    movq  %rsi, %rax          # rax = pointer to current element of a
    movq  %rdx, %r8           # r8 = pointer to current element of counts

.Lloop:
    movq  (%rax), %rdi        # load a[i]
    popcntq %rdi, %rdi        # count set bits
    movq  %rdi, (%r8)         # store counts[i]
    addq  $8, %rax            # a += 8
    addq  $8, %r8             # counts += 8
    incq  %rcx                # i++
    cmpq  %rcx, %rdi_original # compare with n
    jl  .Lloop                # if i < n, continue

    # Actually, let me redo this properly - I need to save n
    # Let me rewrite the function correctly

.Ldone:
    ret

# Let me rewrite this properly

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save n since we need it for the loop
    movq  %rdi, %r9           # r9 = n (preserve)
    testq %rdi, %rdi
    jz  .Ldone2

    xorq  %rcx, %rcx          # rcx = i = 0
    movq  %rsi, %rax          # rax = &a[i]
    movq  %rdx, %r8           # r8 = &counts[i]

.Lloop2:
    movq  (%rax), %rdi        # load a[i]
    popcntq %rdi, %rdi        # popcount
    movq  %rdi, (%r8)         # store counts[i]
    addq  $8, %rax            # advance a pointer
    addq  $8, %r8             # advance counts pointer
    incq  %rcx                # i++
    cmpq  %r9, %rcx           # compare i with n
    jl  .Lloop2               # if i < n, continue

.Ldone2:
    ret

    .size popcount, .-popcount
