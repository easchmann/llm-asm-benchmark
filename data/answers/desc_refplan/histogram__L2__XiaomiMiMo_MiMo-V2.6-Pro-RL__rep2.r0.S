/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * hist[b] = number of i with data[i] == b,  0 <= b < nbins.
 * data values are known to lie in [0, nbins-1], so no bounds check is done.
 */

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        /* ---------- 1) zero the hist array (it is undefined on entry) --- */
        /* fast path: store 4 zeroed qwords (32 bytes) at a time with AVX2  */
        movq    %rdx, %r9
        shrq    $2, %r9                 /* r9 = nbins / 4                  */
        xorq    %rax, %rax              /* rax = index into hist           */
        testq   %r9, %r9
        jz      .Lclear_tail
        vpxor   %ymm0, %ymm0, %ymm0
.Lclear_vec:
        vmovdqu %ymm0, (%rcx,%rax,8)    /* hist[rax .. rax+3] = 0          */
        addq    $4, %rax
        decq    %r9
        jnz     .Lclear_vec

.Lclear_tail:                           /* remaining nbins % 4 elements    */
        cmpq    %rdx, %rax
        jae     .Lclear_done
.Lclear_scalar:
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lclear_scalar
.Lclear_done:

        /* ---------- 2) accumulate the counts ---------------------------- */
        /* tight loop: r8 = *data++, ++hist[r8], n--                        */
        testq   %rdi, %rdi
        jz      .Lret
.Lcount:
        movq    (%rsi), %r8             /* r8 = data[i]  (0 <= r8 < nbins) */
        addq    $8, %rsi
        incq    (%rcx,%r8,8)            /* ++hist[data[i]]                 */
        decq    %rdi
        jnz     .Lcount

.Lret:
        vzeroupper                      /* clean YMM upper halves          */
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
