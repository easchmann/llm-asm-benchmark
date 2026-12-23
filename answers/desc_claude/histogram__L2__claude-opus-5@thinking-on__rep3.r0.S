/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * hist[b] = number of i in [0,n) with data[i] == b
 *
 * x86-64 System V, GNU as, AT&T syntax.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ---- phase 1: zero the output array (nbins longs) ---- */
        xorl    %eax, %eax              /* index into hist */
        pxor    %xmm0, %xmm0
        movq    %rdx, %r8
        andq    $-4, %r8                /* number of longs handled 4-at-a-time */
        je      .Lzero_tail_check

        .p2align 4
.Lzero_loop:
        movups  %xmm0, (%rcx,%rax,8)
        movups  %xmm0, 16(%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lzero_loop

.Lzero_tail_check:
        cmpq    %rdx, %rax
        jae     .Lcount

        .p2align 4
.Lzero_tail:
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lzero_tail

        /* ---- phase 2: accumulate counts ---- */
        /* rdx (nbins) is no longer needed and is reused as a scratch reg. */
.Lcount:
        xorl    %eax, %eax              /* index into data */
        movq    %rdi, %r8
        andq    $-4, %r8                /* elements handled 4-at-a-time */
        je      .Lcount_tail_check

        .p2align 4
.Lcount_loop:
        movq    (%rsi,%rax,8), %r9      /* four independent loads */
        movq    8(%rsi,%rax,8), %r10
        movq    16(%rsi,%rax,8), %r11
        movq    24(%rsi,%rax,8), %rdx
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)
        incq    (%rcx,%rdx,8)
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lcount_loop

.Lcount_tail_check:
        cmpq    %rdi, %rax
        jae     .Ldone

        .p2align 4
.Lcount_tail:
        movq    (%rsi,%rax,8), %r9
        incq    (%rcx,%r9,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lcount_tail

.Ldone:
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
