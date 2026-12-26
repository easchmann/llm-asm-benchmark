/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Registers used: rax (loop index), r8 (current data value).
 * Only caller-saved registers are touched; no stack frame is needed.
 */
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* Zero the nbins counters: hist[b] = 0 for 0 <= b < nbins */
    xorl    %eax, %eax              /* b = 0 */
.Lzero_loop:
    cmpq    %rdx, %rax              /* b >= nbins ? */
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)       /* hist[b] = 0 */
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    /* Count: hist[data[i]]++ for 0 <= i < n */
    xorl    %eax, %eax              /* i = 0 */
.Lcount_loop:
    cmpq    %rdi, %rax              /* i >= n ? */
    jge     .Lcount_done
    movq    (%rsi,%rax,8), %r8      /* r8 = data[i]; 0 <= r8 < nbins */
    incq    (%rcx,%r8,8)            /* hist[data[i]]++ */
    incq    %rax
    jmp     .Lcount_loop
.Lcount_done:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
