/* ------------------------------------------------------------------
   void histogram(long n, const long *data, long nbins, long *hist);

   GNU as (AT&T syntax), x86-64 Linux, System V ABI.
   intra-frame: no calls, no callee-saved registers used.
   ------------------------------------------------------------------ */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

        vpxor   %ymm0, %ymm0, %ymm0

        /* ==========================================================
           1) hist[0 .. nbins-1] = 0
           ========================================================== */
        mov     %rcx, %r8               /* r8  = write pointer into hist      */
        mov     %rdx, %r10              /* r10 = number of bins still to clear */

        cmp     $16, %r10
        jb      .Lclear8
.Lclear16:                              /* 16 qwords = 128 bytes per pass      */
        vmovdqu %ymm0,    (%r8)
        vmovdqu %ymm0,  32(%r8)
        vmovdqu %ymm0,  64(%r8)
        vmovdqu %ymm0,  96(%r8)
        add     $128, %r8
        sub     $16, %r10
        cmp     $16, %r10
        jae     .Lclear16

.Lclear8:
        cmp     $8, %r10
        jb      .Lclear4
        vmovdqu %ymm0,   (%r8)
        vmovdqu %ymm0, 32(%r8)
        add     $64, %r8
        sub     $8, %r10

.Lclear4:
        cmp     $4, %r10
        jb      .Lclear2
        vmovdqu %ymm0, (%r8)
        add     $32, %r8
        sub     $4, %r10

.Lclear2:
        cmp     $2, %r10
        jb      .Lclear1
        vmovdqu %xmm0, (%r8)
        add     $16, %r8
        sub     $2, %r10

.Lclear1:
        test    %r10, %r10
        jz      .Lclear_done
        movq    $0, (%r8)
.Lclear_done:

        /* ==========================================================
           2) hist[data[i]]++ for i = 0 .. n-1
           ========================================================== */
        test    %rdi, %rdi
        jle     .Ldone                  /* n >= 1, kept for safety            */

        lea     (%rsi,%rdi,8), %r8      /* r8 = one-past-end of data          */
        mov     %r8, %r9
        sub     $520, %r9               /* r9 = last batch start that may use */
                                        /*      the data[i+64] lookahead      */
        cmp     %r9, %rsi
        ja      .Ltail                  /* too short for the prefetch loop    */

.Lbatch:
        mov      (%rsi), %rax
        mov     8(%rsi), %r10
        mov    16(%rsi), %rdx
        mov    24(%rsi), %r11
        incq     (%rcx,%rax,8)
        incq   (%rcx,%r10,8)
        incq   (%rcx,%rdx,8)
        incq   (%rcx,%r11,8)

        mov    32(%rsi), %rax
        mov    40(%rsi), %r10
        mov    48(%rsi), %rdx
        mov    56(%rsi), %r11
        incq    (%rcx,%rax,8)
        incq  (%rcx,%r10,8)
        incq  (%rcx,%rdx,8)
        incq  (%rcx,%r11,8)

        /* hide the latency of the random histogram accesses */
        mov   256(%rsi), %rax           /* data[i+32] */
        prefetcht0 (%rcx,%rax,8)
        mov   512(%rsi), %rax           /* data[i+64] */
        prefetcht0 (%rcx,%rax,8)

        add     $64, %rsi
        cmp     %r9, %rsi
        jbe     .Lbatch

.Ltail:
        cmp     %r8, %rsi
        jae     .Ldone
.Ltail_loop:
        mov     (%rsi), %rax
        incq    (%rcx,%rax,8)
        add     $8, %rsi
        cmp     %r8, %rsi
        jb      .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
