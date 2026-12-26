/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 * call-id: 277742
 */

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        /* ---- phase 1: zero out hist[0 .. nbins-1] ---- */
        pxor    %xmm0, %xmm0
        xorq    %r9, %r9                /* i = 0                      */
        movq    %rdx, %r8
        andq    $-4, %r8                /* nbins rounded down to 4    */
        jmp     .Lzcond

.Lzloop:
        movdqu  %xmm0, (%rcx,%r9,8)     /* hist[i..i+1] = 0           */
        movdqu  %xmm0, 16(%rcx,%r9,8)   /* hist[i+2..i+3] = 0         */
        addq    $4, %r9
.Lzcond:
        cmpq    %r8, %r9
        jb      .Lzloop

        jmp     .Lztcond
.Lztail:
        movq    $0, (%rcx,%r9,8)
        addq    $1, %r9
.Lztcond:
        cmpq    %rdx, %r9
        jb      .Lztail

        /* ---- phase 2: accumulate counts ---- */
        /* rdx is free from here on (nbins no longer needed) */
        xorq    %r9, %r9                /* i = 0                      */
        movq    %rdi, %r8
        andq    $-4, %r8                /* n rounded down to 4        */
        jmp     .Lmcond

.Lmloop:
        movq    (%rsi,%r9,8), %rax
        movq    8(%rsi,%r9,8), %r10
        movq    16(%rsi,%r9,8), %r11
        movq    24(%rsi,%r9,8), %rdx
        incq    (%rcx,%rax,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)
        incq    (%rcx,%rdx,8)
        addq    $4, %r9
.Lmcond:
        cmpq    %r8, %r9
        jb      .Lmloop

        jmp     .Lmtcond
.Lmtail:
        movq    (%rsi,%r9,8), %rax
        incq    (%rcx,%rax,8)
        addq    $1, %r9
.Lmtcond:
        cmpq    %rdi, %r9
        jb      .Lmtail

        ret
        .size   histogram, .-histogram
        .section        .note.GNU-stack,"",@progbits
