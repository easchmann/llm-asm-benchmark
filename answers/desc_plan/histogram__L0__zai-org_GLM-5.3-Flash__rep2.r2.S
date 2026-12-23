/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64, GNU/AT&T syntax.
 * Entry: %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
 * Leaf function, no callee-saved registers used, no stack frame.
 */
    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    /* ---- Step 1: zero hist[0 .. nbins-1] ---- */
    /* %rdx = nbins * 8 = byte count to clear.
       All zeroing stores go backward from the end of the
       not-yet-zeroed region, so no byte is written twice. */
    shl     $3, %rdx                /* %rdx = byteCount = nbins * 8 */
    vpxor   %xmm0, %xmm0, %xmm0     /* VEX-encoded: zeroes all of %ymm0 */

.Lzero32:
    cmp     $32, %rdx
    jb      .Lzero16
    vmovdqu %ymm0, -32(%rcx,%rdx)   /* zero 32 bytes = 4 bins */
    sub     $32, %rdx
    jmp     .Lzero32

.Lzero16:
    cmp     $16, %rdx
    jb      .Lzero8
    vmovdqu %xmm0, -16(%rcx,%rdx)   /* zero 16 bytes = 2 bins */
    sub     $16, %rdx

.Lzero8:
    cmp     $8, %rdx
    jb      .Lzero4
    movq    $0, -8(%rcx,%rdx)       /* zero 1 bin (one long) */
    sub     $8, %rdx

.Lzero4:
    test    $4, %rdx
    jz      .Lzero2
    movl    $0, -4(%rcx,%rdx)
    sub     $4, %rdx

.Lzero2:
    test    $2, %rdx
    jz      .Lzero1
    movw    $0, -2(%rcx,%rdx)
    sub     $2, %rdx

.Lzero1:
    test    $1, %rdx
    jz      .Lcount4
    movb    $0, -1(%rcx,%rdx)

    /* ---- Step 2: counting loop ----
       %rdi = elements remaining, %rsi = data pointer,
       %rcx = hist base. No bounds check: every value in data
       is guaranteed to be in [0, nbins-1]. */

.Lcount4:
    cmp     $4, %rdi
    jb      .Lcount1
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    sub     $4, %rdi
    jmp     .Lcount4

.Lcount1:
    test    %rdi, %rdi
    jz      .Ldone
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    sub     $1, %rdi
    jmp     .Lcount1

.Ldone:
    vzeroupper
    ret

    .size   histogram, .-histogram
