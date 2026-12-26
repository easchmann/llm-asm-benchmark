/* popcount: void popcount(long n, const unsigned long *a, long *counts)
 * System V AMD64 ABI:
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r12          # r12 = a
    movq    %rdx, %r13          # r13 = counts
    xorl    %r14d, %r14d        # r14 = i = 0

.Lloop:
    cmpq    %r14, %r15
    je      .Lend

    leaq    (%r12,%r14,8), %rax   # src = a + i*8
    leaq    (%r13,%r14,8), %rcx   # dst = counts + i*8

    movq    (%rax), %rax          # load a[i]

    # Scalar 64-bit popcount
    movq    %rax, %r8
    andq    $0x5555555555555555, %rax
    shrq    $2, %r8
    andq    $0x3333333333333333, %r8
    addq    %r8, %rax
    andq    $0x3333333333333333, %rax
    movq    %rax, %r8
    shrq    $2, %r8
    andq    $0x3333333333333333, %r8
    addq    %r8, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax
    movq    %rax, %r8
    shrq    $4, %r8
    andq    $0x0F0F0F0F0F0F0F0F, %r8
    addq    %r8, %rax
    andq    $0x00FF00FF00FF00FF, %rax
    movq    %rax, %r8
    shrq    $8, %r8
    andq    $0x00FF00FF00FF00FF, %r8
    addq    %r8, %rax
    andq    $0x0000FFFF0000FFFF, %rax
    movq    %rax, %r8
    shrq    $16, %r8
    andq    $0x0000FFFF0000FFFF, %r8
    addq    %r8, %rax
    andq    $0x00000000FFFFFFFF, %rax
    movq    %rax, %r8
    shrq    $32, %r8
    andq    $0x00000000FFFFFFFF, %r8
    addq    %r8, %rax

    movq    %rax, (%rcx)          # store counts[i]

    incq    %r14
    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
