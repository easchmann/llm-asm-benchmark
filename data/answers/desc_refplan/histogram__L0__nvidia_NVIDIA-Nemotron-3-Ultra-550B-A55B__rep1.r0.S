/* histogram.S - x86-64 histogram implementation */
#include <linux/unistd.h>

.section .text
.global histogram
.type histogram, @function

histogram:
    /* ------------------------------------------------------------
     * Arguments (System V AMD64 ABI):
     *   rdi = n        (number of data elements)
     *   rsi = data     (pointer to input array)
     *   rdx = nbins    (number of histogram bins)
     *   rcx = hist     (pointer to output histogram array)
     * ------------------------------------------------------------ */

    /* ---------- 1. Clear histogram array to zero ---------- */
    xorl    %eax, %eax            # bin index = 0
    testq   %rdx, %rdx            # nbins (guaranteed >= 1)
    jle     .Lclear_done          # (not taken, but safe)
.Lclear_loop:
    movq    $0, (%rcx,%rax,8)     # hist[bin] = 0
    incq    %rax
    cmpq    %rdx, %rax
    jne     .Lclear_loop
.Lclear_done:

    /* ---------- 2. Count data values into histogram ---------- */
    xorl    %eax, %eax            # data index i = 0
    testq   %rdi, %rdi            # n (guaranteed >= 1)
    jle     .Lcount_done
.Lcount_loop:
    movq    (%rsi,%rax,8), %r8    # r8 = data[i]
    incq    (%rcx,%r8,8)          # ++hist[data[i]]
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lcount_loop
.Lcount_done:

    ret

.size histogram, .-histogram
