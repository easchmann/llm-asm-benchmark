/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Zeroes hist[0..nbins-1], then for each i in [0, n) increments
 * hist[data[i]]. Uses only caller-saved registers (rax, r8-r10).
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* ---- Phase 1: zero hist[0..nbins-1] ---- */
    xorq    %rax, %rax
.Lzero_loop:
    cmpq    %rdx, %rax
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    /* ---- Phase 2: count ---- */
    xorq    %rax, %rax              /* i = 0 */

    /* Unrolled by 4 while i + 4 <= n */
.Lcount4:
    leaq    4(%rax), %r9
    cmpq    %rdi, %r9
    jg      .Lcount1
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    movq    8(%rsi,%rax,8), %r10
    incq    (%rcx,%r10,8)
    movq    16(%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    movq    24(%rsi,%rax,8), %r10
    incq    (%rcx,%r10,8)
    movq    %r9, %rax
    jmp     .Lcount4

    /* Remaining elements, one at a time */
.Lcount1:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    jmp     .Lcount1

.Ldone:
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
