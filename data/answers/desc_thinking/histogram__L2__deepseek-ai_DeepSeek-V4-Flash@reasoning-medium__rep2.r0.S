/* histogram: count occurrences of each value in data.
   void histogram(long n, const long *data, long nbins, long *hist)
   rdi = n, rsi = data, rdx = nbins, rcx = hist */

    .text
    .globl histogram
histogram:
    /* Save arguments in non-clobbered-by-us registers */
    movq    %rdi, %r8      /* n */
    movq    %rsi, %r9      /* data */
    movq    %rdx, %r10     /* nbins */
    movq    %rcx, %r11     /* hist */

    /* Zero out hist[0..nbins-1] */
    cld
    movq    %r11, %rdi     /* destination = hist */
    movq    %r10, %rcx     /* count = nbins */
    xorq    %rax, %rax     /* value = 0 */
    rep stosq              /* store rax to [rdi], rcx times */

    /* Count occurrences */
    movq    %r9, %rax      /* data pointer */
    movq    %r8, %rcx      /* loop counter = n */

    testq   %rcx, %rcx     /* if n == 0, skip loop */
    jz      .Ldone

.Lloop:
    movq    (%rax), %rdx   /* load data[i] */
    incq    (%r11,%rdx,8)  /* hist[data[i]]++ */
    addq    $8, %rax       /* advance data pointer */
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret
