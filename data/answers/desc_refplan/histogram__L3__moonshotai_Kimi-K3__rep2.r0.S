/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Counts occurrences of each value 0..nbins-1 in data[0..n-1]
 * and stores the counts in hist[0..nbins-1].
 *
 * Uses only caller-saved registers; no stack frame, no calls.
 */
        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        /* ---- 1. Clear hist (contents undefined on entry) ---- */
        xorq    %rax, %rax              /* b = 0 */
.Lclear:
        cmpq    %rdx, %rax              /* b < nbins ? */
        jge     .Lclear_done
        movq    $0, (%rcx,%rax,8)       /* hist[b] = 0 */
        incq    %rax                    /* b++ */
        jmp     .Lclear
.Lclear_done:

        /* ---- 2. Count occurrences ---- */
        xorq    %rax, %rax              /* i = 0 */
.Lcount:
        cmpq    %rdi, %rax              /* i < n ? */
        jge     .Lcount_done
        movq    (%rsi,%rax,8), %r8      /* r8 = data[i] */
        incq    (%rcx,%r8,8)            /* hist[data[i]]++ */
        incq    %rax                    /* i++ */
        jmp     .Lcount
.Lcount_done:

        /* ---- 3. Return ---- */
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
