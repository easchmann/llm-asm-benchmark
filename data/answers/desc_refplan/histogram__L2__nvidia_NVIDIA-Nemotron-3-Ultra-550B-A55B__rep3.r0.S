.text
.globl histogram
.type histogram, @function
histogram:
    /* Save arguments into caller-saved registers */
    movq    %rdi, %r8          /* r8 = n */
    movq    %rsi, %r9          /* r9 = data */
    movq    %rcx, %r10         /* r10 = hist */
    /* rdx = nbins (already in place) */

    /* Zero-initialize hist[0..nbins-1] */
    movq    %r10, %rdi         /* rdi = hist (destination for stosq) */
    movq    %rdx, %rcx         /* rcx = nbins (count for rep) */
    xorq    %rax, %rax         /* rax = 0 (value to store) */
    rep stosq                  /* store 0 to hist[0..nbins-1] */

    /* Counting loop */
    movq    %r8, %rdi          /* rdi = n (loop counter) */
    movq    %r9, %rsi          /* rsi = data (source pointer) */
    /* r10 = hist (base pointer) */
    testq   %rdi, %rdi
    jz      .Lend              /* if n == 0, skip (though n >= 1 per spec) */

.Lcount_loop:
    movq    (%rsi), %r11       /* r11 = data[i] */
    addq    $1, (%r10,%r11,8)  /* hist[data[i]]++ */
    addq    $8, %rsi           /* data++ */
    decq    %rdi               /* n-- */
    jnz     .Lcount_loop

.Lend:
    ret
.size histogram, .-histogram
