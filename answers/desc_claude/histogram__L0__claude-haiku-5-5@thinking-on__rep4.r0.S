/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 arguments:
 *   %rdi = n
 *   %rsi = data
 *   %rdx = nbins
 *   %rcx = hist
 *
 * Clobbers only caller-saved registers: %rax, %r8, %r9, %xmm0.
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Phase 1: hist[0 .. nbins-1] = 0, two quadwords per iteration. */
    pxor    %xmm0, %xmm0
    xorq    %rax, %rax                  /* b = 0 */
    leaq    -2(%rdx), %r9               /* limit = nbins - 2 */

.Lzero_vec:
    cmpq    %r9, %rax                   /* while (b <= nbins - 2) */
    jg      .Lzero_vec_done
    movdqu  %xmm0, (%rcx,%rax,8)        /* hist[b], hist[b+1] = 0 */
    addq    $2, %rax
    jmp     .Lzero_vec

.Lzero_vec_done:
    /* At most one element remains: b == nbins-1 */
    cmpq    %rdx, %rax
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)

.Lzero_done:
    /* Phase 2: for (i = 0; i < n; i++) hist[data[i]]++; */
    xorq    %rax, %rax                  /* i = 0 */

.Lcount:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8          /* bin = data[i] */
    addq    $1, (%rcx,%r8,8)            /* hist[bin]++ */
    addq    $1, %rax
    jmp     .Lcount

.Ldone:
    ret

    .size   histogram, .-histogram

    /* Mark the stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
