/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* Zero hist[0 .. nbins-1] */
        xorl    %eax, %eax
.Lzero_loop:
        cmpq    %rdx, %rax
        jge     .Lzero_done
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero_loop
.Lzero_done:

        /* for (i = 0; i < n; i++) hist[data[i]]++; */
        xorl    %eax, %eax
.Lcount_loop:
        cmpq    %rdi, %rax
        jge     .Lcount_done
        movq    (%rsi,%rax,8), %r8
        addq    $1, (%rcx,%r8,8)
        incq    %rax
        jmp     .Lcount_loop
.Lcount_done:

        ret

        .size   histogram, .-histogram

        /* Mark stack as non-executable */
        .section .note.GNU-stack,"",@progbits
