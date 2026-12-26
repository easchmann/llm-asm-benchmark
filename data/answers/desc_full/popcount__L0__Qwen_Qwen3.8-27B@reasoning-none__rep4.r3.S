/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V calling convention (x86-64 Linux):
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * Uses the classic SWAR (SIMD Within A Register) popcount algorithm
 * for 64-bit integers. All callee-saved registers are preserved.
 */

    .globl popcount
    .type popcount, @function

popcount:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %rcx

    movabsq $0x5555555555555555, %r12
    movabsq $0x3333333333333333, %r13
    movabsq $0x0F0F0F0F0F0F0F0F, %r14
    movabsq $0x7F, %r15

    movq    %rdi, %r8        # r8 = n
    cmpq    $0, %r8
    jle     .Ldone

    # %rsi = a, %rdx = counts
    # We'll loop n times

    xorl    %ecx, %ecx       # counter

.Lloop:
    movq    (%rsi), %rax     # load a[i]

    # SWAR popcount on %rax
    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq    %rax, %r10
    shrq    $1, %r10
    andq    %r12, %r10
    subq    %r10, %rax

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    %rax, %r10
    andq    %r13, %r10
    movq    %rax, %r11
    shrq    $2, %r11
    andq    %r13, %r11
    addq    %r11, %r10

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %r10, %rax
    shrq    $4, %r10
    addq    %r10, %rax
    andq    %r14, %rax

    # Step 4: x = x + (x >> 8) + (x >> 16) + (x >> 32)
    movq    %rax, %r10
    shrq    $8, %r10
    addq    %r10, %rax
    movq    %rax, %r10
    shrq    $16, %r10
    addq    %r10, %rax
    movq    %rax, %r10
    shrq    $32, %r10
    addq    %r10, %rax

    # Step 5: Mask to get the count (max 64, fits in 7 bits)
    andq    %r15, %rax

    movq    %rax, (%rdx)     # store counts[i]

    addq    $8, %rsi
    addq    $8, %rdx
    addl    $1, %ecx

    cmpl    %r8d, %ecx
    jl      .Lloop

.Ldone:
    popq    %rcx
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size popcount, .-popcount
