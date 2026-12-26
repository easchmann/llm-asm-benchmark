/*
 * mvt: matrix-vector transpose multiplication (two separate products)
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * A is an n×n row-major matrix. The function computes:
 *   for i = 0..n-1
 *       x1[i] += Σ_j A[i*n + j] * y_1[j]
 *   for i = 0..n-1
 *       x2[i] += Σ_j A[j*n + i] * y_2[j]
 *
 * Both x1 and x2 are updated in place (initial values are added to).
 *
 * x86-64 System V ABI, AVX/AVX2, no AVX-512.
 */
#include <asm/asm.h>          /* for ENTRY/END if needed */

.section .text
.align 16
.globl mvt
.type mvt, @function
mvt:
    /* Registers on entry (System V):
     *   rdi = n
     *   rsi = x1
     *   rdx = x2
     *   rcx = y_1
     *   r8  = y_2
     *   r9  = A
     *
     * We will use:
     *   r10 = i  (row index)
     *   r11 = j  (column index)
     *   rax = n & -4  (vector loop bound)
     *   r9  = pointer to current row of A (advances by 8*n each row)
     *   ymm2 = accumulator for dot product (x1[i])
     *   ymm3 = broadcast of y_2[i]
     *   ymm4, ymm5 = temporaries
     */

    /* rax = n & -4  (largest multiple of 4 ≤ n) */
    mov     %rdi, %rax
    and     $-4, %rax

    /* i = 0 */
    xor     %r10, %r10

    /* r9 already holds A (base). It will become the current row pointer. */

.align 16
outer_loop:
    /* Exit if i >= n */
    cmp     %rdi, %r10
    jge     done

    /* Clear ymm2 (dot-product accumulator for x1[i]) */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Broadcast y_2[i] into ymm3 */
    vmovsd  (%r8, %r10, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* j = 0 */
    xor     %r11, %r11

.align 16
vector_loop:
    /* Exit vector loop if j >= rax (n & -4) */
    cmp     %rax, %r11
    jge     scalar_loop

    /* Load 4 doubles from A[i][j..j+3] */
    vmovupd (%r9, %r11, 8), %ymm4

    /* ymm2 += ymm4 * y_1[j..j+3] */
    vmulpd  (%rcx, %r11, 8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* x2[j..j+3] += ymm4 * y_2[i]  (ymm3 holds broadcast y_2[i]) */
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx, %r11, 8)

    add     $4, %r11
    jmp     vector_loop

.align 16
scalar_loop:
    /* Reduce ymm2 (4 lanes) to a scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   /* xmm2[0] now holds the sum */

    /* Process remaining columns (j from rax to n-1) */
.align 16
scalar_inner:
    cmp     %rdi, %r11
    jge     end_scalar

    /* Load A[i][j] */
    vmovsd  (%r9, %r11, 8), %xmm4

    /* xmm2 += A[i][j] * y_1[j] */
    vmulsd  (%rcx, %r11, 8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    /* x2[j] += A[i][j] * y_2[i]  (y_2[i] is in xmm3) */
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx, %r11, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx, %r11, 8)

    inc     %r11
    jmp     scalar_inner

end_scalar:
    /* x1[i] += accumulated dot product (in xmm2) */
    vaddsd  (%rsi, %r10, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi, %r10, 8)

    /* Advance to next row: r9 += 8*n */
    lea     (%r9, %rdi, 8), %r9

    inc     %r10
    jmp     outer_loop

done:
    vzeroupper
    ret

.size mvt, .-mvt
