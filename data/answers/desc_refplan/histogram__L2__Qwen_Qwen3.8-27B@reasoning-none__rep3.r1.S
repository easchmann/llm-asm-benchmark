    .text
    .globl histogram
    .type histogram, @function

histogram:
    /*
     * System V x86-64 calling convention:
     *   rdi = n
     *   rsi = data
     *   rdx = nbins
     *   rcx = hist
     *
     * Plan (all caller-saved registers only, no saving needed):
     *   rdi  = n
     *   rsi  = data
     *   rdx  = nbins
     *   rcx  = hist
     *   rax  = loop counter (zeroing, then counting)
     *   r8   = temp for data value
     */

    /* ---- Zero out hist[0..nbins-1] ---- */
    /* Use a simple scalar loop to avoid the bug from previous attempt. */
    xorq    %rax, %rax          /* rax = i = 0 */

.Lzero_loop:
    cmpq    %rdx, %rax
    jge     .Lzero_done
    movq    $0, 0(%rcx, %rax, 8)
    incq    %rax
    jmp     .Lzero_loop

.Lzero_done:

    /* ---- Count: for i = 0; i < n; i++: hist[data[i]]++ ---- */
    xorq    %rax, %rax          /* rax = i = 0 */

.Lcount_loop:
    cmpq    %rdi, %rax
    jge     .Lcount_done
    movq    0(%rsi, %rax, 8), %r8
    incq    0(%rcx, %r8, 8)
    incq    %rax
    jmp     .Lcount_loop

.Lcount_done:

    ret

    .size histogram, .-histogram
