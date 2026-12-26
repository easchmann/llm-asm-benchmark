/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64: n = %rdi, data = %rsi, nbins = %rdx, hist = %rcx
 * Zeroes hist[0..nbins-1], then for each element v of data performs
 * hist[v]++. Values are guaranteed to be in [0, nbins-1], so no
 * bounds checking is needed.
 *
 * Caller-saved registers used: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
 */
    .text
    .globl histogram
    .type histogram, @function

histogram:
    /* Save hist base pointer; %rcx will be used as a walking pointer. */
    movq    %rcx, %r10                  /* r10 = hist base */

    /* ---- Zero hist[0 .. nbins-1] ---- */
    movq    %rdx, %rax
    shlq    $3, %rax                    /* rax = nbins * 8 (total bytes) */
    leaq    (%r10,%rax), %r8            /* r8 = one-past-end of hist     */
    movq    %rax, %r11
    andq    $-32, %r11                  /* bytes covered by 32-byte stores */
    addq    %r10, %r11                  /* r11 = end of vectorized region */

    vpxor   %xmm0, %xmm0, %xmm0         /* ymm0 = 0 */

.Lzero_vec:
    cmpq    %r11, %rcx
    je      .Lzero_tail
    vmovdqu %ymm0, (%rcx)
    addq    $32, %rcx
    jmp     .Lzero_vec

.Lzero_tail:                            /* scalar zeroing of the remainder */
    cmpq    %r8, %rcx
    je      .Lzero_done
    movq    $0, (%rcx)
    addq    $8, %rcx
    jmp     .Lzero_tail

.Lzero_done:
    /* ---- Count occurrences ---- */
    movq    %rsi, %r9                   /* r9 = data pointer */
    movq    %rdi, %rdx                  /* rdx = n */
    andl    $3, %edi                    /* edi = n % 4 (remainder count) */
    shrq    $2, %rdx                    /* rdx = number of 4-element groups */
    testq   %rdx, %rdx
    je      .Lcount_remainder

.Lcount4:
    movq    (%r9), %rax
    incq    (%r10,%rax,8)
    movq    8(%r9), %rax
    incq    (%r10,%rax,8)
    movq    16(%r9), %rax
    incq    (%r10,%rax,8)
    movq    24(%r9), %rax
    incq    (%r10,%rax,8)
    addq    $32, %r9
    decq    %rdx
    jne     .Lcount4

.Lcount_remainder:
    testq   %rdi, %rdi
    je      .Ldone

.Lcount_tail:
    movq    (%r9), %rax
    incq    (%r10,%rax,8)
    addq    $8, %r9
    decl    %edi
    jne     .Lcount_tail

.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram
