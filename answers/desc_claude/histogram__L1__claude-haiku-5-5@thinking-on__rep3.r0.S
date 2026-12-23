/* histogram.S
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Uses only caller-saved registers (rax, rcx, rdx, rdi, rsi, r8-r11),
 * so no prologue or epilogue is needed. Calls no other functions.
 */

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    /* Save arguments in scratch registers. */
    movq    %rdi, %r8               /* r8  = n                */
    movq    %rsi, %r9               /* r9  = data             */
    movq    %rdx, %r10              /* r10 = nbins (unused after zeroing) */
    movq    %rcx, %r11              /* r11 = hist             */

    /* Zero hist[0 .. nbins-1] with rep stosq:
     * rdi = destination, rcx = count (qwords), rax = 0 */
    movq    %r11, %rdi
    movq    %r10, %rcx
    xorl    %eax, %eax
    rep stosq

    /* Accumulate: for i in [0, n): hist[data[i]]++ */
    xorl    %ecx, %ecx              /* rcx = i = 0 */
    testq   %r8, %r8
    jle     .Ldone

    /* rdx = n rounded down to a multiple of 4 (unrolled portion end) */
    movq    %r8, %rdx
    andq    $-4, %rdx

.Lunrolled:
    cmpq    %rdx, %rcx
    jae     .Ltail
    movq    (%r9,%rcx,8), %rax
    addq    $1, (%r11,%rax,8)
    movq    8(%r9,%rcx,8), %rax
    addq    $1, (%r11,%rax,8)
    movq    16(%r9,%rcx,8), %rax
    addq    $1, (%r11,%rax,8)
    movq    24(%r9,%rcx,8), %rax
    addq    $1, (%r11,%rax,8)
    addq    $4, %rcx
    jmp     .Lunrolled

.Ltail:
    cmpq    %r8, %rcx
    jge     .Ldone
    movq    (%r9,%rcx,8), %rax
    addq    $1, (%r11,%rax,8)
    incq    %rcx
    jmp     .Ltail

.Ldone:
    ret

    .size histogram, .-histogram

    /* Mark the stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
