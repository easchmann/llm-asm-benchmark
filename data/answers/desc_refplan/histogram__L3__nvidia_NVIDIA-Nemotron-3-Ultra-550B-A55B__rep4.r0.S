/* x86-64 histogram implementation
 * System V AMD64 ABI
 * Arguments:
 *   rdi = n (long)
 *   rsi = data (const long *)
 *   rdx = nbins (long)
 *   rcx = hist (long *)
 */

.section .text
.global histogram
.type histogram, @function
histogram:
    /* ---------------------------------------------------------
     * Loop 1: zero-initialise hist[0 .. nbins-1]
     * --------------------------------------------------------- */
    xor     %rax, %rax                /* rax = bin index */
.L_clear_loop:
    movq    $0, (%rcx,%rax,8)         /* hist[rax] = 0 */
    inc     %rax
    cmp     %rdx, %rax                /* rax < nbins ? */
    jl      .L_clear_loop

    /* ---------------------------------------------------------
     * Loop 2: count occurrences
     * --------------------------------------------------------- */
    xor     %rax, %rax                /* rax = data index */
.L_count_loop:
    movq    (%rsi,%rax,8), %r8        /* r8 = data[rax] */
    incq    (%rcx,%r8,8)              /* ++hist[r8] */
    inc     %rax
    cmp     %rdi, %rax                /* rax < n ? */
    jl      .L_count_loop

    ret
.size histogram, .-histogram
