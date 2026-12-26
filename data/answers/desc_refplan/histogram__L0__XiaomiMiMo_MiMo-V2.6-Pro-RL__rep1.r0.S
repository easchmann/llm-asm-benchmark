/* void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * hist[0 .. nbins-1] is zeroed, then for each i in 0 .. n-1:
 *     hist[data[i]] += 1
 * data values are guaranteed to be in [0, nbins-1], so no bounds check.
 * Result is left in memory at hist; no return value.
 *
 * Registers used: r8 = hist, r9 = n, rax = i/b, rdx = scratch,
 *                 rcx = counter.  All caller-saved, nothing on the stack.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4,,15
histogram:
        movq    %rdi, %r9               /* r9 = n                */
        movq    %rcx, %r8               /* r8 = hist             */

        /* hist[0 .. nbins-1] = 0
         * rep stosq: rdi = destination, rcx = count, rax = fill value.
         * rsi (data) is untouched by stosq, rdi/rdx are dead after this. */
        xorl    %eax, %eax
        movq    %rdx, %rcx              /* rcx = nbins           */
        cld
        rep     stosq

        /* counting loop (data-dependent addresses -> scalar) */
        xorl    %eax, %eax              /* i = 0                 */
        movq    %r9, %rcx
        shrq    $2, %rcx                /* rcx = n / 4           */
        je      .Ltail                  /* n < 4 -> scalar only  */

        .p2align 4
.Lloop4:
        movq    (%rsi,%rax,8), %rdx
        incq    (%r8,%rdx,8)
        movq    8(%rsi,%rax,8), %rdx
        incq    (%r8,%rdx,8)
        movq    16(%rsi,%rax,8), %rdx
        incq    (%r8,%rdx,8)
        movq    24(%rsi,%rax,8), %rdx
        incq    (%r8,%rdx,8)
        addq    $4, %rax
        decq    %rcx
        jne     .Lloop4

.Ltail:
        cmpq    %r9, %rax
        jge     .Ldone
        .p2align 4
.Lloop1:
        movq    (%rsi,%rax,8), %rdx
        incq    (%r8,%rdx,8)
        addq    $1, %rax
        cmpq    %r9, %rax
        jl      .Lloop1

.Ldone:
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
