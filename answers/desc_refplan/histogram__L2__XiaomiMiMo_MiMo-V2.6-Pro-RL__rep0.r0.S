/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * rax = loop index, r8 = current data value.  Only caller-saved
 * registers are used, so nothing needs to be saved/restored.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ---- pass 1: hist[b] = 0 for 0 <= b < nbins ---- */
        xorl    %eax, %eax              /* b = 0 */
        jmp     .Lclear_test
        .p2align 4
.Lclear_loop:
        movq    $0, (%rcx,%rax,8)       /* hist[b] = 0 */
        incq    %rax                    /* ++b */
.Lclear_test:
        cmpq    %rdx, %rax              /* b < nbins ? */
        jl      .Lclear_loop

        /* ---- pass 2: ++hist[data[i]] for 0 <= i < n ---- */
        xorl    %eax, %eax              /* i = 0 */
        jmp     .Lcount_test
        .p2align 4
.Lcount_loop:
        movq    (%rsi,%rax,8), %r8      /* r8 = data[i]   (0 <= r8 <= nbins-1) */
        incq    (%rcx,%r8,8)            /* hist[data[i]]++ */
        incq    %rax                    /* ++i */
.Lcount_test:
        cmpq    %rdi, %rax              /* i < n ? */
        jl      .Lcount_loop

        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
