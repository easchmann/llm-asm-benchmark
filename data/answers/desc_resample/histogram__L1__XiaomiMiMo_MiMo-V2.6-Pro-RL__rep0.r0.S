/*
 * histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI arguments:
 *   %rdi : n      number of elements of data[]
 *   %rsi : data   pointer to the input array
 *   %rdx : nbins  number of bins of hist[]
 *   %rcx : hist   pointer to the output histogram
 *
 * Only caller-saved registers are touched; no stack frame and no calls.
 * SSE2 is used for the vectorized part (AVX is not required): a 128 bit
 * store reaches the same store bandwidth as a 256 bit store on all
 * relevant micro-architectures, and SSE2 is guaranteed to exist in
 * 64 bit mode.  No AVX-512 instructions are used.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:

        /* =============================================================
         * 1) hist[0 .. nbins-1] = 0
         *    4 elements are cleared per turn (2 SSE2 stores); the last
         *    0..3 elements are cleared with plain scalar stores.
         * ============================================================= */

        movq    %rdx, %r8               /* r8  = elements still to clear  */
        xorl    %eax, %eax              /* rax = index                    */
        pxor    %xmm0, %xmm0            /* zero vector                    */

        cmpq    $4, %r8
        jb      .Lzero_tail

        .p2align 4
.Lzero_vec:
        movdqu  %xmm0,       (%rcx,%rax,8)   /* hist[i],   hist[i+1]     */
        movdqu  %xmm0, 16(%rcx,%rax,8)       /* hist[i+2], hist[i+3]     */
        addq    $4, %rax
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lzero_vec

.Lzero_tail:                            /* at most 3 elements left        */
        testq   %r8, %r8
        jz      .Lcount
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        decq    %r8
        jmp     .Lzero_tail

        /* =============================================================
         * 2) hist[data[i]]++
         *    8 elements per iteration, 8 independent histogram updates so
         *    that several cache misses can be in flight at the same time.
         *    Groups of four loads / four updates, then the 0..7 remaining
         *    elements are handled by the scalar tail loop.
         * ============================================================= */

.Lcount:
        movq    %rdi, %r8
        shrq    $3, %r8                 /* number of groups of eight      */
        jz      .Ltail

        .p2align 4
.Lcount_main:
        movq          (%rsi), %r9
        movq         8(%rsi), %r10
        movq        16(%rsi), %r11
        movq        24(%rsi), %rdx

        addq $1,       (%rcx,%r9 ,8)
        addq $1,       (%rcx,%r10,8)
        addq $1,       (%rcx,%r11,8)
        addq $1,       (%rcx,%rdx,8)

        movq        32(%rsi), %r9
        movq        40(%rsi), %r10
        movq        48(%rsi), %r11
        movq        56(%rsi), %rdx

        addq $1,       (%rcx,%r9 ,8)
        addq $1,       (%rcx,%r10,8)
        addq $1,       (%rcx,%r11,8)
        addq $1,       (%rcx,%rdx,8)

        addq        $64, %rsi
        decq        %r8
        jnz         .Lcount_main

.Ltail:
        movq    %rdi, %r9
        andq    $7, %r9                 /* n & 7 elements left            */
        jz      .Ldone

        .p2align 4
.Ltail_loop:
        movq          (%rsi), %r10
        addq $1,       (%rcx,%r10,8)
        addq        $8, %rsi
        decq        %r9
        jnz         .Ltail_loop

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
