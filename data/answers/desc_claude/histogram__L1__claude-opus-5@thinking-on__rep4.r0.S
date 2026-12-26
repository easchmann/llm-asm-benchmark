/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase 1: zero hist[0..nbins-1]
 * Phase 2: for each element of data, increment the corresponding bin
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .align  16
histogram:
    /* ---------------- Phase 1: zero the histogram ---------------- */
    pxor    %xmm0, %xmm0
    xorl    %eax, %eax              /* rax = bin index */
    movq    %rdx, %r8
    subq    $8, %r8                 /* r8 = nbins - 8 */
    js      .Lz_tail                /* fewer than 8 bins -> scalar tail */

    .align  16
.Lz_loop8:
    movdqu  %xmm0,   (%rcx,%rax,8)
    movdqu  %xmm0, 16(%rcx,%rax,8)
    movdqu  %xmm0, 32(%rcx,%rax,8)
    movdqu  %xmm0, 48(%rcx,%rax,8)
    addq    $8, %rax
    cmpq    %r8, %rax               /* while rax <= nbins-8 */
    jle     .Lz_loop8

    .align  16
.Lz_tail:
    cmpq    %rdx, %rax
    jge     .Lz_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lz_tail
.Lz_done:

    /* ---------------- Phase 2: accumulate ---------------- */
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0 : nothing to do */

    xorl    %eax, %eax              /* rax = i */
    movq    %rdi, %r11
    subq    $4, %r11                /* r11 = n - 4 */
    js      .Lh_tail

    .align  16
.Lh_loop4:
    movq      (%rsi,%rax,8), %r8
    movq     8(%rsi,%rax,8), %r9
    movq    16(%rsi,%rax,8), %r10
    movq    24(%rsi,%rax,8), %rdx
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %rax
    cmpq    %r11, %rax              /* while i <= n-4 */
    jle     .Lh_loop4

    .align  16
.Lh_tail:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    jmp     .Lh_tail

.Ldone:
    ret
    .size   histogram, .-histogram
    .section    .note.GNU-stack,"",@progbits
