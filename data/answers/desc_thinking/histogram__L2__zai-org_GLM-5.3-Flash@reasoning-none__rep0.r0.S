# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n       (number of elements in data, >= 1)
#   rsi = data    (pointer to n longs, every value in [0, nbins))
#   rdx = nbins   (number of bins, >= 1)
#   rcx = hist    (pointer to nbins longs, output, initially undefined)
#
# Computes hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.
#
# Phase 1: zero hist[0 .. nbins-1] with `rep stosq` (handles any nbins).
# Phase 2: one read-modify-write increment per data element, unrolled 4x.
# Only baseline x86-64 integer instructions are used; no calls, and all
# clobbered registers (rax, rcx, rdx, rsi, rdi, r8-r11) are caller-saved.

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* Stash incoming arguments in volatile scratch registers. */
        movq    %rdi, %r8               /* r8  = n    */
        movq    %rsi, %r9               /* r9  = data */
        movq    %rcx, %r10              /* r10 = hist */

        /* ------------------------------------------------------------
         * Zero hist[0 .. nbins-1]:  rdi = dest, rcx = qword count.
         * (cld is defensive; the ABI already guarantees DF = 0.)
         * ------------------------------------------------------------ */
        movq    %r10, %rdi
        movq    %rdx, %rcx
        xorl    %eax, %eax
        cld
        rep stosq                       /* hist[i] = 0 for all bins */

        /* ------------------------------------------------------------
         * Counting phase:
         *   rcx = n / 4   -> full 4-element groups
         *   r8  = n % 4   -> remaining tail elements
         * ------------------------------------------------------------ */
        movq    %r9,  %rsi              /* rsi = data          */
        movq    %r8,  %rcx              /* rcx = n             */
        andl    $3,   %r8d              /* r8  = n % 4 (rem)   */
        shrq    $2,   %rcx              /* rcx = n / 4 (groups)*/
        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lgroup4:                               /* 4 elements per iteration */
        movq    0(%rsi),  %rax
        incq    (%r10, %rax, 8)
        movq    8(%rsi),  %rax
        incq    (%r10, %rax, 8)
        movq    16(%rsi), %rax
        incq    (%r10, %rax, 8)
        movq    24(%rsi), %rax
        incq    (%r10, %rax, 8)
        addq    $32, %rsi
        decq    %rcx
        jne     .Lgroup4

        .p2align 4
.Ltail:
        testl   %r8d, %r8d
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi), %rax
        incq    (%r10, %rax, 8)
        addq    $8, %rsi
        decl    %r8d
        jne     .Ltail_loop

.Ldone:
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
