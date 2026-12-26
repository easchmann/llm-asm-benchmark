/*
 *  void histogram(long n, const long *data, long nbins, long *hist)
 *
 *  System V AMD64:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 *  hist[0 .. nbins-1] = 0
 *  for (i = 0; i < n; i++) hist[data[i]] += 1
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:

        /* r11 keeps the hist base address for the whole function */
        movq    %rcx, %r11

        /* ---------------------------------------------------------------
         * Clear the output histogram:  hist[i] = 0, 0 <= i < nbins
         * --------------------------------------------------------------- */
        xorl    %eax, %eax              /* rax = 0, used for scalar stores */
        vpxor   %ymm0, %ymm0, %ymm0     /* 32 zero bytes                */

        movq    %rdx, %r8               /* r8 = longs still to clear    */
        movq    %rcx, %r9               /* r9 = write cursor            */

        cmpq    $4, %r8
        jb      .Lclear_tail

.Lclear_vec:                            /* clear 4 longs (32 bytes) at a time */
        vmovdqu %ymm0, (%r9)
        addq    $32, %r9
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lclear_vec

.Lclear_tail:                           /* remaining 0..3 longs         */
        testq   %r8, %r8
        jz      .Lclear_done
.Lclear_one:
        movq    %rax, (%r9)             /* single 64-bit store          */
        addq    $8, %r9
        decq    %r8
        jnz     .Lclear_one
.Lclear_done:

        /* ---------------------------------------------------------------
         * Count:  hist[data[i]] += 1,  0 <= i < n  (n >= 1)
         * --------------------------------------------------------------- */
        cmpq    $4, %rdi
        jb      .Lcount_rest

.Lcount_4:                              /* process 4 elements per pass  */
        /* fetch the four bin indices first, so their loads are independent */
        movq    (%rsi), %rax
        movq    8(%rsi), %rdx
        movq    16(%rsi), %r8
        movq    24(%rsi), %r9

        addq    $1, (%r11,%rax,8)
        addq    $1, (%r11,%rdx,8)
        addq    $1, (%r11,%r8,8)
        addq    $1, (%r11,%r9,8)

        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lcount_4

.Lcount_rest:                           /* final 0..3 elements          */
        testq   %rdi, %rdi
        jz      .Lcount_done
.Lcount_1:
        movq    (%rsi), %rax
        addq    $1, (%r11,%rax,8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lcount_1

.Lcount_done:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
