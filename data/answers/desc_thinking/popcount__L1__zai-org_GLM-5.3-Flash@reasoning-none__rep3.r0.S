/* popcount.S
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI (Linux), entry arguments:
 *      rdi = n       (number of elements, >= 1)
 *      rsi = a       (source array, n unsigned 64-bit values)
 *      rdx = counts  (destination array, n signed 64-bit values, output only)
 *
 * For every i in [0, n):
 *      counts[i] = number of set bits in a[i]
 *
 * Uses the scalar POPCNT instruction one element at a time,
 * unrolled by 4 for the bulk, with a byte-accurate tail loop.
 * No other functions are called, no callee-saved registers are touched.
 */

    .text
    .globl  popcount
    .type   popcount, @function

popcount:
    xorl    %r8d, %r8d              /* i = 0                                    */
    movq    %rdi, %rcx              /* rcx = remaining element count            */

.Lblock4:
    cmpq    $4, %rcx                /* do we have a full block of 4?            */
    jb      .Ltail
    popcntq (%rsi,%r8,8),  %r9      /* count bits of a[i+0]                     */
    popcntq 8(%rsi,%r8,8),  %r10    /* count bits of a[i+1]                     */
    popcntq 16(%rsi,%r8,8), %r11    /* count bits of a[i+2]                     */
    popcntq 24(%rsi,%r8,8), %rax    /* count bits of a[i+3]                     */
    movq    %r9,  (%rdx,%r8,8)      /* counts[i+0] = ...                        */
    movq    %r10, 8(%rdx,%r8,8)     /* counts[i+1] = ...                        */
    movq    %r11, 16(%rdx,%r8,8)    /* counts[i+2] = ...                        */
    movq    %rax, 24(%rdx,%r8,8)    /* counts[i+3] = ...                        */
    addq    $4, %r8                 /* i += 4                                   */
    subq    $4, %rcx                /* remaining -= 4                           */
    cmpq    $4, %rcx
    jae     .Lblock4

.Ltail:
    testq   %rcx, %rcx
    je      .Ldone
.Ltail_loop:
    popcntq (%rsi,%r8,8), %rax      /* count bits of a[i]                       */
    movq    %rax, (%rdx,%r8,8)      /* counts[i] = ...                          */
    incq    %r8
    decq    %rcx
    jne     .Ltail_loop

.Ldone:
    ret

    .size   popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
