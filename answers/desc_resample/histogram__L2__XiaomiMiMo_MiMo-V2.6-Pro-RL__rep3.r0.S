/*
 *  void histogram(long n, const long *data, long nbins, long *hist);
 *
 *  System V AMD64 ABI
 *      rdi  =  n        number of elements in data
 *      rsi  =  data     n 64-bit values, every value is in [0, nbins-1]
 *      rdx  =  nbins    number of bins (>= 1)
 *      rcx  =  hist     nbins 64-bit output values (contents are garbage
 *                       on entry, so the array is cleared first)
 *
 *  Only caller-saved registers are used and no other function is called,
 *  therefore no prologue / epilogue is required and every callee-saved
 *  register is preserved automatically.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4,,15
histogram:
        /* ---------------------------------------------------------- */
        /* trivial case: nbins == 1  ->  every value is 0              */
        /* ---------------------------------------------------------- */
        cmpq    $1, %rdx
        je      .Lsingle_bin

        /* save the two structurally important pointers                */
        movq    %rdi, %r9               /* r9  = n                    */
        movq    %rcx, %r8               /* r8  = hist                 */
        movq    %rdx, %rcx              /* rcx = nbins                */
        xorl    %eax, %eax
        movq    %r8, %rdi               /* rdi = hist (for stosq)     */

        /* ---------------------------------------------------------- */
        /* 1) hist[0 .. nbins-1] = 0                                   */
        /*    rep stosq is fastest for large nbins, plain stores are   */
        /*    better for tiny ones because they save the rep start-up  */
        /* ---------------------------------------------------------- */
        cmpq    $32, %rcx
        jae     .Lzero_big

        testq   %rcx, %rcx
        jle     .Lzero_done
.Lzero_small:
        movq    %rax, (%rdi)            /* rax == 0                   */
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lzero_small
        jmp     .Lzero_done

.Lzero_big:
        rep     stosq

.Lzero_done:
        /* ---------------------------------------------------------- */
        /* 2) counting; r8 = hist, rsi = data, r9 = n                  */
        /* ---------------------------------------------------------- */
        testq   %r9, %r9
        jle     .Ldone
        movq    %r9, %rcx
        cmpq    $8, %rcx
        jae     .Lcount8

        /* ------------- remainder of less than 8 elements ----------- */
        .p2align 4,,15
.Ltail:
        testq   %rcx, %rcx
        jle     .Ldone
.Ltail_loop:
        movq    (%rsi), %rax            /* bin = data[i]              */
        addq    $8, %rsi
        incq    (%r8,%rax,8)            /* h[bin]++                   */
        decq    %rcx
        jnz     .Ltail_loop
.Ldone:
        ret

        /* ---- main loop: 8 elements per iteration (64 bytes) ------- */
        .p2align 4,,15
.Lcount8:
        movq    (%rsi), %rax
        incq    (%r8,%rax,8)
        movq    8(%rsi), %rax
        incq    (%r8,%rax,8)
        movq    16(%rsi), %rax
        incq    (%r8,%rax,8)
        movq    24(%rsi), %rax
        incq    (%r8,%rax,8)
        movq    32(%rsi), %rax
        incq    (%r8,%rax,8)
        movq    40(%rsi), %rax
        incq    (%r8,%rax,8)
        movq    48(%rsi), %rax
        incq    (%r8,%rax,8)
        movq    56(%rsi), %rax
        incq    (%r8,%rax,8)
        addq    $64, %rsi
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lcount8
        jmp     .Ltail

        /* ---- nbins == 1: hist[0] = n ----------------------------- */
.Lsingle_bin:
        movq    %rdi, (%rcx)
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
