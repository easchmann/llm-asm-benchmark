/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 * Uses only caller-saved registers (rax, r8); nothing is saved or restored.
 * No external calls, no vector instructions: the counting loop uses
 * data-dependent addresses, so it is done with scalar 64-bit increments.
 */
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* 1. Clear hist[0 .. nbins-1] (its initial contents are undefined). */
    xor     %eax, %eax              /* b = 0                    */
1:
    cmp     %rdx, %rax              /* while (b < nbins)        */
    jge     2f
    movq    $0, (%rcx,%rax,8)       /*   hist[b] = 0            */
    inc     %rax                    /*   b++                    */
    jmp     1b

    /* 2. Count. Every data[i] is in [0, nbins-1], so no bounds check. */
2:
    xor     %eax, %eax              /* i = 0                    */
3:
    cmp     %rdi, %rax              /* while (i < n)            */
    jge     4f
    mov     (%rsi,%rax,8), %r8      /*   r8 = data[i]           */
    incq    (%rcx,%r8,8)            /*   hist[data[i]]++        */
    inc     %rax                    /*   i++                    */
    jmp     3b

    /* 3. Return. */
4:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
