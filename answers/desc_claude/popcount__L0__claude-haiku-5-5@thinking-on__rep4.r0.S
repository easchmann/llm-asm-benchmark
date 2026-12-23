/* popcount.S
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For each i in [0, n), counts[i] = number of set bits in a[i].
 *
 * Arguments (System V AMD64):
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * Uses a branch-free SWAR (SIMD-within-a-register) bit count, so the
 * running time does not depend on the number of set bits. Only
 * general-purpose integer instructions are used, so no CPU feature
 * beyond baseline x86-64 is required. The function makes no calls.
 */

    .text
    .globl  popcount
    .type   popcount, @function

popcount:
    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0: nothing to do

    xorl    %eax, %eax              # i = 0

.Lloop:
    movq    (%rsi,%rax,8), %r8      # v = a[i]

    # Step 1: pairs of bits.
    # v = v - ((v >> 1) & 0x5555...)
    movq    %r8, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %r8

    # Step 2: nibbles.
    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movabsq $0x3333333333333333, %r10
    movq    %r8, %r9
    andq    %r10, %r9
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r9, %r8

    # Step 3: bytes.
    # v = (v + (v >> 4)) & 0x0f0f...
    movq    %r8, %r9
    shrq    $4, %r9
    addq    %r9, %r8
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %r8

    # Step 4: horizontal byte sum into the top byte, then extract it.
    movabsq $0x0101010101010101, %r10
    imulq   %r10, %r8
    shrq    $56, %r8

    movq    %r8, (%rdx,%rax,8)     # counts[i] = c
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
