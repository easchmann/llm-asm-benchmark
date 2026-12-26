/* -------------------------------------------------------------------------
 *   void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   System V AMD64 (Linux) calling convention
 *       %rdi = n        number of elements of data
 *       %rsi = data     input  array,  n     64-bit values, each in [0, nbins-1]
 *       %rdx = nbins    number of bins
 *       %rcx = hist     output array, nbins 64-bit counters (uninitialised)
 *
 *   Algorithm
 *       1) hist[0 .. nbins-1] = 0          (AVX2, 4 counters per store)
 *       2) for every data value b:  ++hist[b]
 *
 *   Register use while counting:
 *       %rdi = elements still to do, %rsi = current data pointer,
 *       %rcx = hist base, %rax/%r8..%r14 = the 8 values of the iteration.
 * ------------------------------------------------------------------------- */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        pushq   %r12
        pushq   %r13
        pushq   %r14

/* ------------------------------------------------------------------ *
 *  1)  clear the histogram                                            *
 *      %r8 = nbins, %rax = index, %r9 = number of 4-wide vector steps *
 * ------------------------------------------------------------------ */
        movq    %rdx, %r8               /* %r8 = nbins                    */
        xorl    %eax, %eax             /* %rax = index = 0               */
        movq    %r8, %r9
        shrq    $2, %r9                 /* %r9 = nbins >> 2               */
        jz      .Lzero_tail

        vpxor   %ymm0, %ymm0, %ymm0
.Lzero_vec:
        vmovdqu %ymm0, (%rcx,%rax,8)    /* zero hist[i .. i+3]            */
        addq    $4, %rax
        decq    %r9
        jnz     .Lzero_vec

.Lzero_tail:
        cmpq    %r8, %rax
        jae     .Lzero_done
.Lzero_tail_loop:
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        cmpq    %r8, %rax
        jb      .Lzero_tail_loop
.Lzero_done:
        vzeroupper

/* ------------------------------------------------------------------ *
 *  2)  count the data, 8 elements per (unrolled) iteration            *
 *      8 independent read-modify-writes keep the CPU well pipelined   *
 * ------------------------------------------------------------------ */
        cmpq    $8, %rdi
        jb      .Ltail

        .p2align 4
.Lloop8:
        movq      (%rsi), %rax
        movq     8(%rsi), %r8
        movq    16(%rsi), %r9
        movq    24(%rsi), %r10
        movq    32(%rsi), %r11
        movq    40(%rsi), %r12
        movq    48(%rsi), %r13
        movq    56(%rsi), %r14
        addq    $64, %rsi
        subq    $8, %rdi

        incq    (%rcx,%rax,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)
        incq    (%rcx,%r12,8)
        incq    (%rcx,%r13,8)
        incq    (%rcx,%r14,8)

        cmpq    $8, %rdi
        jae     .Lloop8

/* ------------------------------------------------------------------ *
 *  3)  remaining 1..7 elements                                        *
 * ------------------------------------------------------------------ */
.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
