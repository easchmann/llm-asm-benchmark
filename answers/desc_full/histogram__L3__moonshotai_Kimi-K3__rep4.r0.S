/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * hist[b] = number of times value b (0 <= b < nbins) occurs in data.
 * All data values are guaranteed to be in [0, nbins-1].
 */
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* Zero hist[0 .. nbins-1] with rep stosq */
    movq    %rdi, %r9           /* r9  = n (rdi is needed for stosq)   */
    movq    %rcx, %r8           /* r8  = hist (rcx is needed for stosq)*/
    movq    %rcx, %rdi          /* rdi = destination = hist            */
    movq    %rdx, %rcx          /* rcx = count = nbins                 */
    xorl    %eax, %eax          /* fill value 0                        */
    rep stosq

    /* Nothing to count if n <= 0 (spec says n >= 1, but be safe) */
    testq   %r9, %r9
    jle     .Ldone

    /* Main loop, 4 elements per iteration */
    movq    %r9, %r10
    shrq    $2, %r10            /* r10 = n / 4 */
    je      .Lrest

    .p2align 4
.Lloop4:
    movq    0(%rsi),  %rax
    movq    8(%rsi),  %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r11
    incq    (%r8,%rax,8)        /* hist[data[i+0]]++ */
    incq    (%r8,%rcx,8)        /* hist[data[i+1]]++ */
    incq    (%r8,%rdx,8)        /* hist[data[i+2]]++ */
    incq    (%r8,%r11,8)        /* hist[data[i+3]]++ */
    addq    $32, %rsi
    decq    %r10
    jne     .Lloop4

.Lrest:
    andq    $3, %r9             /* remaining n % 4 elements */
    je      .Ldone
.Ltail:
    movq    (%rsi), %rax
    incq    (%r8,%rax,8)        /* hist[data[i]]++ */
    addq    $8, %rsi
    decq    %r9
    jne     .Ltail

.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
