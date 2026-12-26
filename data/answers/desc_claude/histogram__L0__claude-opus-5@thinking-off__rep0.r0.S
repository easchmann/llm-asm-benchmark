/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * rdi = n
 * rsi = data
 * rdx = nbins
 * rcx = hist
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ---- Phase 1: zero hist[0..nbins-1] ---- */
        testq   %rdx, %rdx
        jle     .Lzero_done            /* nbins >= 1 per contract, but be safe */

        movq    %rdx, %rax             /* rax = remaining bins */
        movq    %rcx, %r8              /* r8  = write cursor */

        cmpq    $16, %rax
        jb      .Lzero_tail

        /* vector zero: 16 longs (128 bytes) per iteration */
        vpxor   %xmm0, %xmm0, %xmm0

.Lzero_loop128:
        vmovdqu %ymm0, 0(%r8)
        vmovdqu %ymm0, 32(%r8)
        vmovdqu %ymm0, 64(%r8)
        vmovdqu %ymm0, 96(%r8)
        addq    $128, %r8
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lzero_loop128

        testq   %rax, %rax
        je      .Lzero_vzu

        cmpq    $4, %rax
        jb      .Lzero_vzu_tail

.Lzero_loop32:
        vmovdqu %ymm0, 0(%r8)
        addq    $32, %r8
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_loop32

.Lzero_vzu_tail:
        testq   %rax, %rax
        je      .Lzero_vzu

        xorl    %r9d, %r9d
.Lzero_scalar1:
        movq    %r9, 0(%r8)
        addq    $8, %r8
        decq    %rax
        jne     .Lzero_scalar1

.Lzero_vzu:
        vzeroupper
        jmp     .Lzero_done

        /* small nbins (< 16): plain scalar stores */
.Lzero_tail:
        xorl    %r9d, %r9d
.Lzero_scalar2:
        movq    %r9, 0(%r8)
        addq    $8, %r8
        decq    %rax
        jne     .Lzero_scalar2

.Lzero_done:

        /* ---- Phase 2: accumulate ---- */
        testq   %rdi, %rdi
        jle     .Ldone

        xorl    %eax, %eax             /* rax = i = 0 */

        movq    %rdi, %r11
        andq    $-4, %r11              /* r11 = n & ~3  (main-loop bound) */
        jz      .Lacc_tail

        .p2align 4
.Lacc_loop4:
        movq    0(%rsi,%rax,8), %r8
        movq    8(%rsi,%rax,8), %r9
        movq    16(%rsi,%rax,8), %r10
        movq    24(%rsi,%rax,8), %rdx

        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%rdx,8)

        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lacc_loop4

.Lacc_tail:
        cmpq    %rdi, %rax
        jae     .Ldone

        .p2align 4
.Lacc_loop1:
        movq    (%rsi,%rax,8), %r8
        incq    (%rcx,%r8,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lacc_loop1

.Ldone:
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
