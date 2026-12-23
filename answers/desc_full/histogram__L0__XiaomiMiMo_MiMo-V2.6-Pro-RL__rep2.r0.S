/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V x86-64 ABI:  %rdi = n,  %rsi = data,  %rdx = nbins,  %rcx = hist
 *
 * Self contained (no calls).  Only caller saved registers are used, so the
 * function needs no prologue/epilogue and no stack frame.
 *
 * Step 1 zeroes hist[0:nbins] with SSE2 (baseline x86-64, so it runs on any
 * x86-64 CPU) - 32 bytes per iteration plus a 16/8/0 byte tail.
 * Step 2 issues the scatter bincrements; they cannot be vectorised without
 * AVX-512 scatter, so they are scalar, unrolled by four to expose memory
 * level parallelism for the (possibly cache-missing) histogram bins.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        .cfi_startproc

        /* %r8 = hist (base pointer, live until the end)
           %r9 = n                                         */
        movq    %rcx, %r8
        movq    %rdi, %r9

        /* --------------------------------------------------------------
         * 1) for (b = 0; b < nbins; b++) hist[b] = 0;
         *    %rdi = write pointer,  %rcx = qwords left to write
         * -------------------------------------------------------------- */
        pxor    %xmm0, %xmm0            /* zero vector                 */
        movq    %rcx, %rdi
        movq    %rdx, %rcx
        cmpq    $4, %rcx
        jb      .Lz_tail
        .p2align 4
.Lz_loop:
        movdqu  %xmm0, (%rdi)           /* 4 qwords = 32 bytes         */
        movdqu  %xmm0, 16(%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lz_loop

.Lz_tail:                               /* 3 or 2 or 1 or 0 left       */
        cmpq    $2, %rcx
        jb      .Lz_last
        movdqu  %xmm0, (%rdi)           /* 2 qwords                    */
        addq    $16, %rdi
        subq    $2, %rcx
.Lz_last:
        testq   %rcx, %rcx
        jz      .Lz_done
        movq    $0, (%rdi)              /* 1 qword                     */
.Lz_done:

        /* --------------------------------------------------------------
         * 2) for (i = 0; i < n; i++) hist[data[i]]++;
         *    %rdi = read pointer,  %r10 = number of 4-element groups,
         *    %r9  = tail count (n & 3)
         * -------------------------------------------------------------- */
        movq    %rsi, %rdi
        movq    %r9, %r10
        shrq    $2, %r10
        andq    $3, %r9
        testq   %r10, %r10
        jz      .Ltail
        .p2align 4
.Lloop:
        movq     (%rdi), %rax           /* data[i+0]                   */
        movq     8(%rdi), %rdx          /* data[i+1]                   */
        movq    16(%rdi), %rsi          /* data[i+2]                   */
        movq    24(%rdi), %r11          /* data[i+3]                   */
        incq    (%r8,%rax,8)            /* hist[data[i+0]]++           */
        incq    (%r8,%rdx,8)
        addq    $32, %rdi
        incq    (%r8,%rsi,8)
        incq    (%r8,%r11,8)
        decq    %r10
        jnz     .Lloop

.Ltail:                                 /* 3 or 2 or 1 or 0 left       */
        cmpq    $2, %r9
        jb      .Ltail1
        movq     (%rdi), %rax
        movq     8(%rdi), %rdx
        incq    (%r8,%rax,8)
        incq    (%r8,%rdx,8)
        addq    $16, %rdi
        subq    $2, %r9
.Ltail1:
        testq   %r9, %r9
        jz      .Ldone
        movq    (%rdi), %rax
        incq    (%r8,%rax,8)
.Ldone:
        ret

        .cfi_endproc
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
