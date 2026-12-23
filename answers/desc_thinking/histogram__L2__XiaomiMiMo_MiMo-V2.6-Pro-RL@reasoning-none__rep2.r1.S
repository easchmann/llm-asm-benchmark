/*
 * Assembly implementation of:
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI calling convention.
 * n    -> %rdi
 * data -> %rsi
 * nbins-> %rdx
 * hist -> %rcx
 */

        .section .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* Zero out hist array first */
        xor     %eax, %eax
        mov     %rcx, %r8           /* r8 = hist pointer */
        mov     %rdx, %r9           /* r9 = nbins counter */
        test    %r9, %r9
        jz      .Lphase1_done

.Lzero_loop:
        movq    $0, (%r8)
        add     $8, %r8
        dec     %r9
        jnz     .Lzero_loop

.Lphase1_done:
        /* If n == 0, return */
        test    %rdi, %rdi
        jz      .Lreturn

        mov     %rdi, %r10          /* r10 = remaining count */
        mov     %rsi, %r11          /* r11 = data pointer */

        /* Vectorized loop: process 4 longs per iteration using AVX2 */

.Lvec_loop:
        cmp     $4, %r10
        jl      .Lscalar_loop

        /* Load 4 long longs into ymm0 */
        vmovdqu (%r11), %ymm0
        add     $32, %r11
        sub     $4, %r10

        /* b0 = bits[63:0] */
        vmovq   %xmm0, %rax
        incq    (%rcx, %rax, 8)

        /* b1 = bits[127:64] */
        vpextrq $1, %xmm0, %rax
        incq    (%rcx, %rax, 8)

        /* Move upper 128 bits to xmm1 */
        vextracti128 $1, %ymm0, %xmm1

        /* b2 = bits[63:0] of xmm1 */
        vmovq   %xmm1, %rax
        incq    (%rcx, %rax, 8)

        /* b3 = bits[127:64] of xmm1 */
        vpextrq $1, %xmm1, %rax
        incq    (%rcx, %rax, 8)

        jmp     .Lvec_loop

.Lscalar_loop:
        test    %r10, %r10
        jz      .Lreturn

.Ls_loop:
        movq    (%r11), %rax
        add     $8, %r11
        dec     %r10
        incq    (%rcx, %rax, 8)
        test    %r10, %r10
        jnz     .Ls_loop

        /* fall through to return */

.Lreturn:
        vzeroupper
        ret

        .size   histogram, .-histogram
