/* histogram.S
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Uses only caller-saved registers (rax, rcx, rdi, r9, r10, r11), so no
 * prologue/epilogue is needed. Makes no calls.
 */

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    /* Save arguments in registers that survive rep stosq */
    movq    %rdi, %r9           /* r9  = n                     */
    movq    %rsi, %r10          /* r10 = data                  */
    movq    %rcx, %r11          /* r11 = hist                  */

    /* Step 1: hist[0..nbins-1] = 0 */
    movq    %r11, %rdi          /* rdi = destination           */
    movq    %rdx, %rcx          /* rcx = count = nbins         */
    xorl    %eax, %eax          /* rax = 0 (store value)       */
    rep stosq                   /* DF is clear per the ABI     */

    /* Step 2: for i in [0, n): hist[data[i]]++ */
    xorl    %eax, %eax          /* rax = i = 0                 */
    testq   %r9, %r9
    jle     .Ldone              /* n <= 0: nothing to count    */

.Lloop:
    movq    (%r10,%rax,8), %rcx /* rcx = data[i]               */
    addq    $1, (%r11,%rcx,8)   /* hist[data[i]] += 1          */
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lloop

.Ldone:
    ret

    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
