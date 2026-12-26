    .text
    .globl histogram
    .p2align 4

/* void histogram(long n, const long *data, long nbins, long *hist)
 * System V AMD64 args:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */
histogram:
    /* Save hist base pointer for the counting loop. */
    movq    %rcx, %r9

    /* ---- Zero hist: nbins * 8 bytes ---- */
    movq    %rdx, %r8
    shlq    $3, %r8              /* r8 = byte length = nbins*8 */

    movq    %r8, %r10
    shrq    $5, %r10             /* r10 = number of 32-byte chunks */
    movq    %r8, %r11
    andq    $31, %r11            /* r11 = remaining bytes (< 32) */
    shrq    $3, %r11             /* r11 = remaining longs (multiple of 8 bytes since nbins*8 is a multiple of 8) */

    vpxor   %xmm0, %xmm0, %xmm0  /* zero vector (upper ymm half zeroed too) */

    testq   %r10, %r10
    je      2f
1:  vmovdqu %ymm0, (%rcx)        /* store 4 longs at a time */
    addq    $32, %rcx
    decq    %r10
    jne     1b

2:  testq   %r11, %r11
    je      4f
3:  movq    $0, (%rcx)           /* zero remainder, one long per iteration */
    addq    $8, %rcx
    decq    %r11
    jne     3b

    /* ---- Counting loop ---- */
4:  testq   %rdi, %rdi
    je      6f
    xorl    %eax, %eax           /* i = 0 */
5:  movq    (%rsi,%rax,8), %rdx  /* v = data[i] (in [0, nbins-1]) */
    incq    (%r9,%rdx,8)         /* hist[v]++ */
    incq    %rax
    cmpq    %rdi, %rax
    jb      5b

6:  vzeroupper
    ret

    .size   histogram, .-histogram
