/* histogram: void histogram(long n, const long *data, long nbins, long *hist) */
    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Args: %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist */

    /* ---------- Zero out hist ---------- */
    movq   %rdx, %r8          /* r8 = nbins (remaining entries) */
    movq   %rcx, %r9          /* r9 = hist pointer */

    /* Use AVX2 to zero 4 longs at a time (32 bytes) */
    vpxor  %ymm0, %ymm0, %ymm0
    cmpq   $4, %r8
    jb     2f                 /* if nbins < 4, go to scalar remainder */

1:  /* vector loop */
    vmovdqu %ymm0, (%r9)      /* store 4 zeroed longs */
    subq   $4, %r8
    addq   $32, %r9
    cmpq   $4, %r8
    jae    1b

2:  /* scalar remainder (0 to 3 elements) */
    testq  %r8, %r8
    jz     3f
    movq   $0, (%r9)
    addq   $8, %r9
    decq   %r8
    jnz    2b

3:  /* ---------- Count occurrences ---------- */
    movq   %rdi, %r9          /* r9 = n */
    movq   %rsi, %r10         /* r10 = data pointer */
    movq   %rcx, %r11         /* r11 = hist pointer */
    xorl   %r8d, %r8d         /* r8 = i = 0 */

    testq  %r9, %r9
    jz     5f                 /* if n == 0, skip (n >= 1 by spec, but safe) */

4:  /* main loop */
    movq   (%r10, %r8, 8), %rax    /* rax = data[i] */
    incq   (%r11, %rax, 8)         /* hist[ data[i] ]++ */
    incq   %r8
    cmpq   %r9, %r8
    jl     4b

5:  vzeroupper                    /* clear upper YMM bits */
    ret
    .size histogram, .-histogram
