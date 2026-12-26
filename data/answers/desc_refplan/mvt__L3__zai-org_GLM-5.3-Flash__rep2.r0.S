    .text
    .globl  mvt
    .type   mvt, @function

/* void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * System V: n -> rdi, x1 -> rsi, x2 -> rdx, y_1 -> rcx,
 *           y_2 -> r8, A -> r9
 *
 * Register usage (only caller-saved registers):
 *   r10  : row index i
 *   r11  : n (constant)
 *   rax  : n & -4  (vectorized column limit)
 *   rdi  : column index j
 *   r9   : pointer to current row of A (advances by 8*n bytes per row)
 *   ymm2 : 4-lane dot product accumulator of row i with y_1
 *   ymm3 : y_2[i] broadcast
 *   ymm4, ymm5 : temporaries
 */
mvt:
    mov     r11, rdi                    /* r11 = n */
    mov     rax, rdi
    and     rax, -4                     /* rax = n4 = n & -4 */
    xor     r10d, r10d                  /* i = 0 */

.Lrow:
    cmp     r10, r11                    /* i < n ? */
    jge     .Ldone

    vxorpd  ymm2, ymm2, ymm2            /* clear dot-product accumulator */
    vbroadcastsd ymm3, [r8 + r10*8]     /* ymm3 = y_2[i] (all lanes) */

    xor     edi, edi                    /* j = 0 */
.Lvec:
    cmp     rdi, rax                    /* j < n4 ? */
    jge     .Lvecdone

    vmovupd ymm4, [r9 + rdi*8]          /* A[i][j..j+3] */
    vmulpd  ymm5, ymm4, [rcx + rdi*8]   /* A[i][j..j+3] * y_1[j..j+3] */
    vaddpd  ymm2, ymm2, ymm5            /* accumulate dot product lanes */
    vmulpd  ymm4, ymm4, ymm3            /* A[i][j..j+3] * y_2[i] */
    vaddpd  ymm4, ymm4, [rdx + rdi*8]   /* += x2[j..j+3] */
    vmovupd [rdx + rdi*8], ymm4         /* store back to x2[j..j+3] */

    add     rdi, 4
    jmp     .Lvec

.Lvecdone:
    /* horizontal reduction of the 4 lanes in ymm2 */
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4            /* xmm2 = [a1+a3, a0+a2] */
    vpermilpd xmm4, xmm2, 1
    vaddsd  xmm4, xmm2, xmm4            /* xmm4 low = full sum */

.Lscl:
    cmp     rdi, r11                    /* j < n ? */
    jge     .Lscldone

    vmovsd  xmm5, [r9 + rdi*8]          /* A[i][j] */
    vmulsd  xmm5, xmm5, [rcx + rdi*8]   /* * y_1[j] */
    vaddsd  xmm4, xmm4, xmm5            /* sum += ... */
    vmulsd  xmm5, xmm5, xmm3            /* A[i][j] * y_2[i] */
    vaddsd  xmm5, xmm5, [rdx + rdi*8]   /* + x2[j] */
    vmovsd  [rdx + rdi*8], xmm5         /* store back to x2[j] */

    inc     rdi
    jmp     .Lscl

.Lscldone:
    /* x1[i] += sum; x1[i] currently holds its initial value */
    vaddsd  xmm4, xmm4, [rsi + r10*8]
    vmovsd  [rsi + r10*8], xmm4

    lea     r9, [r9 + r11*8]            /* advance to next row of A */
    inc     r10
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
