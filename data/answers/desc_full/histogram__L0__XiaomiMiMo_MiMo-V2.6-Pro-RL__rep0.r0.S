/*  void histogram(long n, const long *data, long nbins, long *hist)
 *
 *  System V AMD64 ABI:
 *      rdi = n      rsi = data      rdx = nbins      rcx = hist
 *
 *  Callee-saved registers are never touched, so no prologue/epilogue
 *  frame is needed.  All temporaries used are caller-saved.
 *      r8  = base of hist          (kept for the whole function)
 *      r9  = n                     (kept for the whole function)
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:

        movq    %rcx, %r8                 /* r8 = hist base                */
        movq    %rdi, %r9                 /* r9 = n                        */

        /* ================================================================
           1) hist[b] = 0  for b in [0, nbins)
           ================================================================ */

        /* k = number of leading qwords that bring hist to a 32B boundary */
        movq    %rcx, %rax
        shrq    $3, %rax
        negq    %rax
        andl    $3, %eax                  /* k in {0,1,2,3}                */
        cmpq    %rdx, %rax
        cmova   %rdx, %rax                /* k = min(k, nbins)             */
        subq    %rax, %rdx                /* qwords left after the head    */

        testq   %rax, %rax
        jz      .Lzero_vec
.Lzero_head:
        movq    $0, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jnz     .Lzero_head

        /* rcx is now 32-byte aligned: blast 32 bytes at a time            */
        .p2align 4
.Lzero_vec:
        movq    %rdx, %rax
        shrq    $2, %rax                  /* full 32-byte blocks           */
        jz      .Lzero_tail
        vpxor   %ymm0, %ymm0, %ymm0
.Lzero_vec_lp:
        vmovdqa %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jnz     .Lzero_vec_lp

.Lzero_tail:                              /* 0..3 leftover qwords          */
        andl    $3, %edx
        testq   %rdx, %rdx
        jz      .Lcount
.Lzero_tail_lp:
        movq    $0, (%rcx)
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lzero_tail_lp

        /* ================================================================
           2) hist[data[i]]++  for i in [0, n)
           ================================================================ */
        .p2align 4
.Lcount:
        testq   %r9, %r9
        jz      .Ldone
        cmpq    $68, %r9                  /* need i+64 < n in the fast loop*/
        jb      .Lcount_small

        /* Unrolled x4, with a look-ahead (64 elements = 512 bytes) used to
           prefetch the bin of a future element.  The look-ahead *load* is
           only executed while i + 64 <= n - 1, so it never reads past the
           end of data; the prefetch instructions themselves never fault. */
        .p2align 4
.Lcount_fast:
        movq      (%rsi),   %rax
        movq    8(%rsi),    %rdx
        movq   16(%rsi),    %rcx
        movq   24(%rsi),    %r10

        addq    $1, (%r8, %rax, 8)
        prefetcht0 512(%rsi)              /* warm up data[i+64] line       */
        addq    $1, (%r8, %rdx, 8)
        movq    512(%rsi),  %r11          /* data[i+64]  (in bounds)       */
        addq    $1, (%r8, %rcx, 8)
        prefetcht0 (%r8, %r11, 8)         /* warm up that element's bin     */
        addq    $1, (%r8, %r10, 8)

        addq    $32, %rsi
        subq    $4, %r9
        cmpq    $68, %r9
        jae     .Lcount_fast

        .p2align 4
.Lcount_small:
        testq   %r9, %r9
        jz      .Ldone
.Lcount_small_lp:
        movq    (%rsi), %rax
        addq    $1, (%r8, %rax, 8)
        addq    $8, %rsi
        decq    %r9
        jnz     .Lcount_small_lp

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
