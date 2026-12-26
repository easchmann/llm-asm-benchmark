/*
 * popcount: count set bits in each element of array a
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V x86-64 calling convention:
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * Uses the POPCNT instruction (available on x86-64 v2+).
 * Only volatile registers are modified (%rdi, %rsi, %rdx, %rax, %rcx),
 * so no stack frame or callee-saved register preservation is needed.
 */

    .globl popcount
    .type popcount, @function

popcount:
    # %rdi = n
    # %rsi = a
    # %rdx = counts
    testq   %rdi, %rdi
    je      .Ldone

.Lloop:
    movq    (%rsi), %rax      # load a[i]
    popcntq %rax, %rax        # count set bits
    movq    %rax, (%rdx)      # store counts[i]
    addq    $8, %rsi          # a += 8
    addq    $8, %rdx          # counts += 8
    decq    %rdi              # n--
    jnz     .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
