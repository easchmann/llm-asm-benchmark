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
 *   rdi  : column index j
 *   rax  : n & -4 (vectorized column limit)
 *   r9   : pointer to current row of A (advances by 8*n bytes per row)
 *   ymm2 : 4-lane dot product accumulator of row i with y_1
 *   ymm3 : y_2[i] broadcast
 *   ymm4, ymm5, xmm5, xmm6 : temporaries
 */
mvt:
    movq    %rdi, %r11                  /* r11 = n */
    movq    %rdi, %rax
    andq    $-4, %rax                   /* rax = n4 = n & -4 */
    xorl    %r10d, %r10d                /* i = 0 */

.Lrow:
    cmpq    %r11, %r10                  /* i < n ? */
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2         /* clear dot-product accumulator */
    vbroadcastsd (%r8,%r10,8), %ymm3    /* ymm3 = y_2[i] in all lanes */

    xorl    %edi, %edi                  /* j = 0 */
.Lvec:
    cmpq    %rax, %rdi                  /* j < n4 ? */
    jge     .Lvecdone

    vmovupd (%r9,%rdi,8), %ymm4         /* ymm4 = A[i][j..j+3] */
    vmulpd  (%rcx,%rdi,8), %ymm4, %ymm5 /* ymm5 = A[i][j..j+3] * y_1[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2         /* accumulate dot product lanes */
    vmulpd  %ymm4, %ymm3, %ymm4         /* ymm4 = A[i][j..j+3] * y_2[i] */
    vaddpd  (%rdx,%rdi,8), %ymm4, %ymm4 /* += x2[j..j+3] */
    vmovupd %ymm4, (%rdx,%rdi,8)        /* store back to x2[j..j+3] */

    addq    $4, %rdi
    jmp     .Lvec

.Lvecdone:
    /* horizontal reduction of the 4 lanes in ymm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2         /* xmm2 = [a1+a3, a0+a2] */
    vpermilpd $1, %xmm2, %xmm4          /* xmm4 = [a0+a2, a1+a3] */
    vaddsd  %xmm2, %xmm4, %xmm4         /* xmm4 low = full sum */

.Lscl:
    cmpq    %r11, %rdi                  /* j < n ? */
    jge     .Lscldone

    vmovsd  (%r9,%rdi,8), %xmm5         /* xmm5 = A[i][j] */
    vmulsd  %xmm5, %xmm3, %xmm6         /* xmm6 = A[i][j] * y_2[i] */
    vaddsd  (%rdx,%rdi,8), %xmm6, %xmm6 /* + x2[j] */
    vmovsd  %xmm6, (%rdx,%rdi,8)        /* store back to x2[j] */
    vmulsd  (%rcx,%rdi,8), %xmm5, %xmm5 /* xmm5 = A[i][j] * y_1[j] */
    vaddsd  %xmm5, %xmm4, %xmm4         /* sum += ... */

    incq    %rdi
    jmp     .Lscl

.Lscldone:
    /* x1[i] += sum; x1[i] currently holds its initial value */
    vaddsd  (%rsi,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r10,8)

    leaq    (%r9,%r11,8), %r9           /* advance to next row of A */
    incq    %r10
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
