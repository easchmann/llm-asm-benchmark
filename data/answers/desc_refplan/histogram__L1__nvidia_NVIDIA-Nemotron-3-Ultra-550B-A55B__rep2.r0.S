/* histogram.S
 * x86-64 implementation of histogram function.
 * System V AMD64 ABI, AT&T syntax.
 */

.section .text
.globl histogram
.type histogram, @function

histogram:
    /* Arguments:
     *   rdi = n (number of elements in data)
     *   rsi = data (pointer to array of long)
     *   rdx = nbins (number of bins)
     *   rcx = hist (pointer to output array of long, length nbins)
     *
     * All registers used are caller-saved; no need to preserve.
     */

    /* -------- Clear hist array -------- */
    xorq    %rax, %rax            /* rax = bin index */
    testq   %rdx, %rdx            /* nbins == 0? */
    jle     .Lclear_done          /* (nbins >= 1 per spec, but be safe) */
.Lclear_loop:
    movq    $0, (%rcx,%rax,8)     /* hist[rax] = 0 */
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lclear_loop
.Lclear_done:

    /* -------- Count data values -------- */
    xorq    %rax, %rax            /* rax = data index */
    testq   %rdi, %rdi            /* n == 0? */
    jle     .Lcount_done
.Lcount_loop:
    movq    (%rsi,%rax,8), %r8    /* r8 = data[rax] */
    /* Increment hist[r8] */
    incq    (%rcx,%r8,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcount_loop
.Lcount_done:

    ret

.size histogram, .-histogram
