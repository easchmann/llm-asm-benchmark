/* histogram.S - x86-64 histogram implementation */

.globl histogram
.type histogram, @function

histogram:
    /* Arguments (System V AMD64 ABI):
     *   RDI = n (number of data elements)
     *   RSI = data (pointer to input array)
     *   RDX = nbins (number of histogram bins)
     *   RCX = hist (pointer to output histogram array)
     *
     * All registers used are caller-saved; nothing is saved to the stack.
     */

    /* ---------- 1. Clear histogram bins to zero ---------- */
    xorq    %rax, %rax            /* RAX = 0 (value to store) */
    xorq    %r8, %r8              /* R8 = bin index */
    testq   %rdx, %rdx            /* nbins >= 1 guaranteed, but test anyway */
    jz      1f                    /* skip if nbins == 0 (should not happen) */

.Lclear:
    movq    %rax, (%rcx, %r8, 8)  /* hist[R8] = 0 */
    incq    %r8                   /* ++R8 */
    cmpq    %rdx, %r8             /* R8 == nbins ? */
    jne     .Lclear               /* loop until all bins cleared */

    /* ---------- 2. Count data values into histogram ---------- */
1:  testq   %rdi, %rdi            /* n >= 1 guaranteed */
    jz      .Lend                 /* skip if n == 0 (should not happen) */

.Lcount:
    movq    (%rsi), %r8           /* R8 = data[i] */
    incq    (%rcx, %r8, 8)        /* ++hist[data[i]] */
    addq    $8, %rsi              /* advance data pointer */
    decq    %rdi                  /* --n */
    jne     .Lcount               /* loop until all elements processed */

.Lend:
    ret

.size histogram, .-histogram
