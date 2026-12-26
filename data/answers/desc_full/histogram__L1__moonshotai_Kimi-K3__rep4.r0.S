/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Clobbers only caller-saved registers; makes no calls.
 */
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    movq    %rdi, %r8               /* r8 = n  (free rdi for rep stosq) */
    movq    %rcx, %r9               /* r9 = hist base (free rcx)         */

    /* --- zero hist[0 .. nbins-1] --- */
    xorl    %eax, %eax              /* fill value: 0                     */
    movq    %r9, %rdi               /* destination pointer = hist        */
    movq    %rdx, %rcx              /* count = nbins (qwords)            */
    rep stosq                       /* DF is 0 per the ABI; fills nbins
                                       64-bit zeros into hist            */

    /* --- for each i: hist[data[i]] += 1 --- */
    xorl    %ecx, %ecx              /* i = 0                             */
.Lhistogram_loop:
    movq    (%rsi,%rcx,8), %rax     /* rax = data[i]  (0 <= rax < nbins) */
    addq    $1, (%r9,%rax,8)        /* hist[rax] += 1                    */
    incq    %rcx                    /* i++                               */
    cmpq    %r8, %rcx               /* i < n ?                           */
    jb      .Lhistogram_loop

    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
