/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */
    .text
    .p2align 4
    .globl  histogram
    .type   histogram, @function
histogram:
    /* ---- zero hist[0 .. nbins-1] (contents are undefined on entry) ---- */
    pxor    %xmm0, %xmm0
    xorl    %eax, %eax              /* i = 0 */
    movq    %rdx, %r8
    andq    $-2, %r8                /* largest even value <= nbins */
.Lzero_vec:
    cmpq    %r8, %rax
    jge     .Lzero_tail
    movups  %xmm0, (%rcx,%rax,8)    /* hist[i] = hist[i+1] = 0 */
    addq    $2, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdx, %rax              /* runs at most once (odd nbins) */
    jge     .Lcount_init
    movq    $0, (%rcx,%rax,8)

.Lcount_init:
    /* ---- count: for each data[i], hist[data[i]]++ ---- */
    xorl    %eax, %eax              /* i = 0 */
.Lcount_loop:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %r9      /* value = data[i] (0 .. nbins-1) */
    incq    (%rcx,%r9,8)            /* hist[value]++ */
    incq    %rax
    jmp     .Lcount_loop
.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
