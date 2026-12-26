        .text

/* void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * 1) hist[0 .. nbins-1] = 0                     (SSE2: 2 qwords/store + tail)
 * 2) for i in 0 .. n-1: hist[data[i]]++         (scalar, 4x unrolled)
 *
 * Every data value is in [0, nbins-1], so no bounds check is needed.
 *
 * Registers: r9 = n, r8 = hist, rdi = hist walker (dead after step 1),
 *            rax = i / b, rcx = counter, rdx = scratch.  All caller-saved,
 *            nothing is saved on the stack, no calls.
 */
        .globl  histogram
        .type   histogram, @function
        .p2align 4,,15
histogram:
        movq    %rdi, %r9               /* r9  = n                */
        movq    %rcx, %r8               /* r8  = hist             */
        movq    %rcx, %rdi              /* rdi = hist (walker)    */

        /* ---- zero hist[0 .. nbins-1] ---- */
        pxor    %xmm0, %xmm0            /* zero vector            */
        movq    %rdx, %rax
        shrq    $1, %rax                /* rax = nbins / 2  (16-byte stores) */
        je      .Lz_tail                /* nbins == 1 -> tail only */

        .p2align 4
.Lz_loop:
        movdqu  %xmm0, (%rdi)           /* write 2 zeroed qwords  */
        addq    $16, %rdi
        decq    %rax
        jne     .Lz_loop

.Lz_tail:
        testb   $1, %dl                 /* nbins odd -> one qword left */
        jz      .Lz_done
        movq    $0, (%rdi)
.Lz_done:

        /* ---- hist[data[i]]++ ---- */
        xorl    %eax, %eax              /* i = 0                  */
        movq    %r9, %rcx
        shrq    $2, %rcx                /* rcx = n / 4 groups      */
        je      .Ltail                  /* n < 4 -> scalar only    */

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
