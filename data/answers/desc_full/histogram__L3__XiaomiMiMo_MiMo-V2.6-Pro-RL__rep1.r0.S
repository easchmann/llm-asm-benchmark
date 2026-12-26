/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:
 *   rdi = n            (number of elements in data)
 *   rsi = data         (pointer to n 64-bit values, each in [0, nbins-1])
 *   rdx = nbins        (number of bins)
 *   rcx = hist         (output array of nbins 64-bit counters)
 *
 * Algorithm:
 *   1) zero nbins longs at hist                 (one `rep stosq`)
 *   2) walk data 4 elements at a time and do
 *        hist[data[i]]++
 *      with unrolled, mostly FP-independent RMW stores.
 *
 * No other function is called, no stack frame is used.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        .cfi_startproc

        /* ---- set up registers ------------------------------------- */
        movq    %rdi, %r8           /* r8  = n                       */
        movq    %rcx, %r9           /* r9  = hist  (permanent base)  */
        movq    %rdx, %rcx          /* rcx = nbins (rep count)       */
        movq    %r9, %rdi           /* rdi = hist  (stosq destination) */
        xorl    %eax, %eax          /* value to store = 0            */

        /* ---- hist[b] = 0 for all b in [0, nbins) ------------------ */
        rep     stosq               /* zero nbins * 8 bytes          */

        movq    %r8, %rdx           /* rdx = remaining element count */
        testq   %rdx, %rdx
        jz      .Ldone

        /* ---- main loop: 4 elements per iteration ------------------ */
        cmpq    $4, %rdx
        jb      .Ltail
        .p2align 4
.Lunroll4:
        movq    (%rsi),        %rax
        movq    8(%rsi),       %r10
        movq    16(%rsi),      %r11
        movq    24(%rsi),      %rdi

        incq    (%r9,%rax,8)
        incq    (%r9,%r10,8)
        incq    (%r9,%r11,8)
        incq    (%r9,%rdi,8)

        addq    $32, %rsi
        subq    $4,  %rdx
        cmpq    $4,  %rdx
        jae     .Lunroll4

        /* ---- tail: remaining 1..3 (or 0) elements ----------------- */
        .p2align 4
.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone
.Ltail1:
        movq    (%rsi), %rax
        incq    (%r9,%rax,8)
        addq    $8, %rsi
        decq    %rdx
        jnz     .Ltail1

.Ldone:
        ret
        .cfi_endproc
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
