/* mvt.S - Matrix-Vector Transpose multiplication with AVX2 */
#include <linux/errno.h>
#include <linux/unistd.h>

/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A) */
.text
.global mvt
.type   mvt, @function
.align  16

mvt:
    /* Arguments: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A */
    /* Caller-saved registers used: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 */
    /* r10 = row index i, r11 = column index j, rax = n & -4 */

    mov     rax, rdi            /* rax = n */
    and     rax, -4             /* rax = n_vec = n & ~3 */
    xor     r10, r10            /* i = 0 */

.Louter:
    cmp     r10, rdi
    jge     .Lend               /* if i >= n, exit */

    vxorpd  ymm2, ymm2, ymm2    /* clear dot-product accumulator */
    vxorpd  xmm0, xmm0, xmm0    /* clear scalar sum for this row */

    /* broadcast y_2[i] to ymm3 and keep scalar copy in xmm4 */
    vbroadcastsd ymm3, [r8 + 8*r10]
    vmovsd  xmm4, xmm3          /* xmm4 = y_2[i] */

    xor     r11, r11            /* j = 0 */

.Lvec_loop:
    cmp     r11, rax
    jge     .Lscalar_loop       /* if j >= n_vec, go to scalar tail */

    /* Load 4 elements of A[i][j..j+3] */
    vmovupd ymm4, [r9 + 8*r11]  /* ymm4 = A row elements */
    /* Load 4 elements of y_1[j..j+3] */
    vmovupd ymm5, [rcx + 8*r11] /* ymm5 = y_1 elements */

    /* ymm2 += A * y_1 */
    vmulpd  ymm5, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm5

    /* x2[j..j+3] += A * y_2[i] */
    vmovupd ymm5, [rdx + 8*r11] /* load x2 */
    vmulpd  ymm4, ymm4, ymm3    /* A * y_2[i] */
    vaddpd  ymm5, ymm5, ymm4
    vmovupd [rdx + 8*r11], ymm5 /* store x2 */

    add     r11, 4
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     r11, rdi
    jge     .Lreduce            /* if j >= n, reduce vector accumulator */

    /* Scalar dot product for x1 */
    vmovsd  xmm5, [r9 + 8*r11]  /* A_ij */
    vmovsd  xmm6, [rcx + 8*r11] /* y_1_j */
    vmulsd  xmm5, xmm5, xmm6
    vaddsd  xmm0, xmm0, xmm5

    /* Scalar update for x2 */
    vmovsd  xmm5, [rdx + 8*r11] /* x2_j */
    vmovsd  xmm6, [r9 + 8*r11]  /* A_ij */
    vmulsd  xmm6, xmm6, xmm4    /* A_ij * y_2_i */
    vaddsd  xmm5, xmm5, xmm6
    vmovsd  [rdx + 8*r11], xmm5

    inc     r11
    jmp     .Lscalar_loop

.Lreduce:
    /* Horizontal sum of ymm2 (4 doubles) into xmm0 */
    vextractf128 xmm1, ymm2, 1
    vaddpd  xmm2, xmm2, xmm1
    vhaddpd xmm2, xmm2, xmm2
    vaddsd  xmm0, xmm0, xmm2

    /* x1[i] += sum */
    vmovsd  xmm1, [rsi + 8*r10]
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  [rsi + 8*r10], xmm1

    /* Advance to next row: A += n * sizeof(double) */
    lea     r9, [r9 + rdi*8]

    inc     r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
