    .text
    .globl  histogram
    .type   histogram, @function

/* void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */
histogram:
    /* ---- Phase 1: zero hist[0 .. nbins-1] ---- */
    pxor    %xmm0, %xmm0
    xorl    %eax, %eax              /* byte-ish index counter in elements */

    /* handle one element at a time until 16-byte aligned (or done) */
.Lz_align:
    cmpq    %rdx, %rax
    jge     .Lzero_done
    movq    %rcx, %r8
    leaq    (%r8,%rax,8), %r8
    testl   $15, %r8d
    je      .Lz_main
    movq    $0, (%r8)
    incq    %rax
    jmp     .Lz_align

.Lz_main:
    /* vector body: 8 longs (64 bytes) per iteration */
    movq    %rdx, %r9
    subq    %rax, %r9               /* remaining */
    cmpq    $8, %r9
    jl      .Lz_tail4

.Lz_loop8:
    leaq    (%rcx,%rax,8), %r8
    movdqa  %xmm0, 0(%r8)
    movdqa  %xmm0, 16(%r8)
    movdqa  %xmm0, 32(%r8)
    movdqa  %xmm0, 48(%r8)
    addq    $8, %rax
    movq    %rdx, %r9
    subq    %rax, %r9
    cmpq    $8, %r9
    jge     .Lz_loop8

.Lz_tail4:
    movq    %rdx, %r9
    subq    %rax, %r9
    cmpq    $2, %r9
    jl      .Lz_tail1
    leaq    (%rcx,%rax,8), %r8
    movdqa  %xmm0, 0(%r8)
    addq    $2, %rax
    jmp     .Lz_tail4

.Lz_tail1:
    cmpq    %rdx, %rax
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax

.Lzero_done:

    /* ---- Phase 2: accumulate ---- */
    /* r11 = n, rsi = data, rcx = hist */
    movq    %rdi, %r11
    xorl    %eax, %eax              /* i = 0 */

    cmpq    $4, %r11
    jl      .Lh_tail

    movq    %r11, %r10
    andq    $-4, %r10               /* r10 = n rounded down to multiple of 4 */

.Lh_loop4:
    movq    0(%rsi,%rax,8), %r8
    movq    8(%rsi,%rax,8), %r9
    incq    (%rcx,%r8,8)
    movq    16(%rsi,%rax,8), %r8
    incq    (%rcx,%r9,8)
    movq    24(%rsi,%rax,8), %r9
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r9,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lh_loop4

.Lh_tail:
    cmpq    %r11, %rax
    jge     .Lh_done
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    jmp     .Lh_tail

.Lh_done:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
