/*
 *  void histogram(long n, const long *data, long nbins, long *hist);
 *
 *  System V AMD64 :  rdi = n,  rsi = data,  rdx = nbins,  rcx = hist
 *
 *  hist[b] = number of i with data[i] == b,  0 <= b < nbins
 *      - every data[i] is in [0, nbins-1]
 *      - hist is output-only
 *      - the two arrays do not overlap
 */

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        movq    %rdi, %r11              /* r11 = n                 */
        movq    %rsi, %r10              /* r10 = data pointer      */
        movq    %rcx, %r8               /* r8  = hist (fixed base) */

        /* ---------- 1) clear hist[0 .. nbins-1] ---------------------- */

        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax              /* rax = running store ptr */

        testq   $31, %rax               /* already 32-byte aligned? */
        jz      .Lz_vec
.Lz_align:                              /* align up one element a time */
        vmovq   %xmm0, (%rax)
        addq    $8, %rax
        decq    %rdx
        jz      .Lz_done
        testq   $31, %rax
        jnz     .Lz_align
.Lz_vec:                                /* 4 elements (32 B) per store  */
        cmpq    $4, %rdx
        jb      .Lz_tail
        vmovdqa %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rdx
        jmp     .Lz_vec
.Lz_tail:                               /* remaining 0..3 elements      */
        testq   %rdx, %rdx
        jz      .Lz_done
.Lz_tail1:
        vmovq   %xmm0, (%rax)
        addq    $8, %rax
        decq    %rdx
        jnz     .Lz_tail1
.Lz_done:

        /* ---------- 2) accumulate ------------------------------- */
        /* fast path taken only when at least 16 elements are left  */

        cmpq    $16, %r11
        jb      .Ltail

.Lloop8:                                /* 8 elements per iteration     */
        prefetcht0 256(%r10)            /* stream ahead in data        */

        movq    0(%r10),  %rax
        movq    8(%r10),  %rdx
        movq    16(%r10), %rcx
        movq    24(%r10), %rsi
        movq    32(%r10), %rdi
        movq    40(%r10), %r9

        incq    (%r8,%rax,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%rcx,8)
        movq    48(%r10), %rax
        incq    (%r8,%rsi,8)
        movq    56(%r10), %rdx
        incq    (%r8,%rdi,8)
        incq    (%r8,%r9,8)
        incq    (%r8,%rax,8)
        incq    (%r8,%rdx,8)

        /* warm the bins of the next two values (>= 16 left => in bounds) */
        movq    64(%r10), %rax
        movq    72(%r10), %rdx
        prefetcht0 (%r8,%rax,8)
        prefetcht0 (%r8,%rdx,8)

        addq    $64, %r10
        subq    $8, %r11
        cmpq    $16, %r11
        jae     .Lloop8

        /* ---------- 3) left-over elements ----------------------- */

.Ltail:
        cmpq    $4, %r11
        jb      .Ltail1
.Ltail4:
        movq    0(%r10),  %rax
        movq    8(%r10),  %rdx
        movq    16(%r10), %rcx
        movq    24(%r10), %rsi
        incq    (%r8,%rax,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%rcx,8)
        incq    (%r8,%rsi,8)
        addq    $32, %r10
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .Ltail4
.Ltail1:
        testq   %r11, %r11
        jz      .Ldone
        movq    (%r10), %rax
        incq    (%r8,%rax,8)
        addq    $8, %r10
        decq    %r11
        jnz     .Ltail1

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
