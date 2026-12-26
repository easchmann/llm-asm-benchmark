/* trmv.S - Lower triangular matrix-vector multiplication (row-major)
 * void trmv(long n, const double *L, const double *x, double *y)
 * Computes y[i] = sum_{j=0}^{i} L[i*n + j] * x[j] for i = 0..n-1.
 * Uses AVX2 (256-bit) for vectorized inner product.
 */

#include <linux/unistd.h>  // Not strictly needed, but good for .S files

.section .text
.balign 16
.globl trmv
.type trmv, @function

trmv:
    /* System V AMD64 calling convention:
     *   RDI = n
     *   RSI = L (base pointer)
     *   RDX = x (base pointer)
     *   RCX = y (base pointer)
     * All are caller-saved. We'll keep them in registers.
     */

    /* Quick exit if n <= 0 (though problem states n >= 1) */
    testq   %rdi, %rdi
    jle     .Ldone

    /* r10 = row stride in bytes = n * 8 */
    imulq   $8, %rdi, %r10

    /* r8 = current row pointer (starts at L) */
    movq    %rsi, %r8

    /* r9 = row index i */
    xorq    %r9, %r9

.Lrow_loop:
    /* ------------------------------------------------------------
     * Compute y[i] = dot(L[i, 0..i], x[0..i])
     * ------------------------------------------------------------ */

    /* Vector accumulator (256-bit) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* j = column index */
    xorq    %r11, %r11

    /* Number of 4-element vectors in this row: (i+1) / 4 */
    leaq    1(%r9), %rax
    shrq    $2, %rax          /* rax = vector_count */
    testq   %rax, %rax
    jz      .Lscalar_loop     /* skip vector loop if i < 3 */

.Lvector_loop:
    /* Load 4 doubles from L[row] + j*8 */
    vmovupd (%r8,%r11,8), %ymm1
    /* Load 4 doubles from x + j*8 */
    vmovupd (%rdx,%r11,8), %ymm2
    /* Multiply */
    vmulpd  %ymm2, %ymm1, %ymm1
    /* Accumulate */
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r11          /* j += 4 */
    decq    %rax
    jnz     .Lvector_loop

    /* ------------------------------------------------------------
     * Horizontal sum of ymm0 -> xmm0 (scalar)
     * ------------------------------------------------------------ */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd       %xmm1, %xmm0, %xmm0 /* add high to low */
    vhaddpd      %xmm0, %xmm0, %xmm0 /* hadd low 128 -> sum in low 64 bits */

.Lscalar_loop:
    /* Process remaining 0..3 elements (j <= i) */
    cmpq    %r11, %r9
    jl      .Lstore_result          /* if j > i, we're done */

    movsd   (%r8,%r11,8), %xmm1     /* L[i,j] */
    mulsd   (%rdx,%r11,8), %xmm1    /* * x[j] */
    addsd   %xmm1, %xmm0            /* accumulate */

    incq    %r11
    jmp     .Lscalar_loop

.Lstore_result:
    /* Store y[i] */
    movsd   %xmm0, (%rcx,%r9,8)

    /* ------------------------------------------------------------
     * Advance to next row
     * ------------------------------------------------------------ */
    addq    %r10, %r8        /* L_row += stride */
    incq    %r9              /* i++ */
    cmpq    %r9, %rdi
    jne     .Lrow_loop

.Ldone:
    ret

.size trmv, .-trmv
