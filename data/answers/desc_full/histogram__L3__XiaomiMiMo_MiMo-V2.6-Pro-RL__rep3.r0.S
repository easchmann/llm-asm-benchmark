/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:  rdi = n,  rsi = data,  rdx = nbins,  rcx = hist
 *
 * Every value in data[] is guaranteed to be in [0, nbins-1], so no bounds
 * checks are needed.  Only caller-saved registers are used, the red zone is
 * not touched and no other function is called.
 */

        .text

        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:

        /* ==================== 1) hist[] = 0 (AVX2) ==================== */
        vpxor   %ymm0, %ymm0, %ymm0

        cmpq    $4, %rdx
        jb      .Lz_scalar              /* nbins < 4  ->  32-byte stores illegal */

        vmovdqu %ymm0, (%rcx)           /* [H, H+32)                        */

        movq    %rcx, %r8
        addq    $31, %r8
        andq    $-32, %r8               /* cur = align_up(H, 32)            */

        leaq    (%rcx,%rdx,8), %r9      /* end = H + nbins*8                */

        /* 4 aligned 32-byte stores (128 B) per iteration */
        .p2align 4
.Lz_loop128:
        leaq    128(%r8), %r10
        cmpq    %r10, %r9               /* end ? cur+128                    */
        jb      .Lz_loop32
        vmovdqa %ymm0, (%r8)
        vmovdqa %ymm0, 32(%r8)
        vmovdqa %ymm0, 64(%r8)
        vmovdqa %ymm0, 96(%r8)
        movq    %r10, %r8
        jmp     .Lz_loop128

        /* remaining aligned stores (at most 3) */
        .p2align 4
.Lz_loop32:
        leaq    32(%r8), %r10
        cmpq    %r10, %r9               /* end ? cur+32                     */
        jb      .Lz_tail
        vmovdqa %ymm0, (%r8)
        movq    %r10, %r8
        jmp     .Lz_loop32

        /* overlapping covering write of the last 32 bytes */
.Lz_tail:
        vmovdqu %ymm0, -32(%r9)         /* [end-32, end), overlaps safely   */
        jmp     .Lz_done

        /* tiny nbins: plain scalar clearing */
        .p2align 4
.Lz_scalar:
        xorq    %r8, %r8
.Lz_scalar_loop:
        movq    $0, (%rcx,%r8,8)
        incq    %r8
        cmpq    %rdx, %r8
        jb      .Lz_scalar_loop

.Lz_done:
        /* ==================== 2) counting ============================ */
        movq    %rdi, %rdx              /* rdx = n   (nbins not needed now) */
        andq    $-8, %rdi               /* m = n & ~7  (main-loop count)    */
        andq    $7, %rdx                /* t = n & 7   (tail count)         */
        xorq    %rax, %rax              /* i = 0                            */
        testq   %rdi, %rdi
        jz      .Ltail

        /* 8 elements per iteration:
           two independent groups of 4 loads + 4 read-modify-writes,
           so loads of the next group overlap the increments of the last. */
        .p2align 4
.Lloop8:
        movq    (%rsi,%rax,8),   %r8
        movq    8(%rsi,%rax,8),  %r9
        movq    16(%rsi,%rax,8), %r10
        movq    24(%rsi,%rax,8), %r11

        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)

        movq    32(%rsi,%rax,8), %r8
        movq    40(%rsi,%rax,8), %r9
        movq    48(%rsi,%rax,8), %r10
        movq    56(%rsi,%rax,8), %r11

        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)

        addq    $8, %rax
        cmpq    %rdi, %rax
        jb      .Lloop8

        /* remaining 0..7 elements */
.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi,%rax,8), %r8
        incq    (%rcx,%r8,8)
        addq    $1, %rax
        subq    $1, %rdx
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
