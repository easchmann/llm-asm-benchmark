/* histogram.S  --  void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * 1) zero hist[0 .. nbins-1]
 * 2) for each i: ++hist[data[i]]
 *
 * Only SSE2 is used (always available on x86-64), no calls, no AVX-512.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ---------------- phase 1: clear the output bins ---------------- */
        pxor    %xmm0, %xmm0
        mov     %rdx, %r8               /* bins remaining            */
        mov     %rcx, %r9               /* running output pointer    */

        cmp     $8, %r8
        jb      .Lzero_tail

        .p2align 4
.Lzero_64:                              /* 8 longs = 64 bytes / iter */
        movdqu  %xmm0,   (%r9)
        movdqu  %xmm0, 16(%r9)
        movdqu  %xmm0, 32(%r9)
        movdqu  %xmm0, 48(%r9)
        add     $64, %r9
        sub     $8, %r8
        cmp     $8, %r8
        jae     .Lzero_64

.Lzero_tail:
        cmp     $2, %r8
        jb      .Lzero_one

        .p2align 4
.Lzero_16:                              /* 2 longs = 16 bytes / iter */
        movdqu  %xmm0, (%r9)
        add     $16, %r9
        sub     $2, %r8
        cmp     $2, %r8
        jae     .Lzero_16

.Lzero_one:
        test    %r8, %r8
        jz      .Lcount
        movq    $0, (%r9)               /* at most one single long left */

        /* ---------------- phase 2: accumulate counts -------------------- */
.Lcount:
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %r8
        shr     $2, %r8                 /* number of 4-element blocks */
        jz      .Lcount_tail

        .p2align 4
.Lcount_4:
        mov       (%rsi), %rax
        mov      8(%rsi), %r9
        mov     16(%rsi), %r10
        mov     24(%rsi), %r11
        addq    $1, (%rcx,%rax,8)
        addq    $1, (%rcx,%r9,8)
        addq    $1, (%rcx,%r10,8)
        addq    $1, (%rcx,%r11,8)
        add     $32, %rsi
        dec     %r8
        jnz     .Lcount_4

.Lcount_tail:
        and     $3, %rdi                /* 0..3 leftover elements */
        jz      .Ldone

        .p2align 4
.Lcount_1:
        mov     (%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        add     $8, %rsi
        dec     %rdi
        jnz     .Lcount_1

.Ldone:
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
