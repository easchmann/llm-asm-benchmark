    .text
    .globl histogram
    .type histogram, @function

/* void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */
histogram:
    /* ---- zero hist[0 .. nbins-1] (contents are undefined) ---- */
    pxor    %xmm0, %xmm0
    mov     %rcx, %r8           /* write pointer              */
    mov     %rdx, %r9
    shr     $1, %r9             /* number of 16-byte chunks   */
    jz      .Lzero_tail
.Lzero_loop:
    movdqu  %xmm0, (%r8)
    add     $16, %r8
    dec     %r9
    jnz     .Lzero_loop
.Lzero_tail:
    test    $1, %rdx            /* odd nbins: one leftover    */
    jz      .Lcount_setup
    movq    $0, (%r8)

    /* ---- count occurrences ---- */
.Lcount_setup:
    lea     (%rsi,%rdi,8), %r9  /* end of data                */
.Lcount_loop:
    cmp     %r9, %rsi
    jae     .Ldone
    mov     (%rsi), %rax        /* bin index = data[i]        */
    add     $8, %rsi
    incq    (%rcx,%rax,8)       /* hist[bin]++                */
    jmp     .Lcount_loop
.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
