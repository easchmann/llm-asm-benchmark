/* mvt: x1 = x1 + A*y_1, x2 = x2 + A^T*y_2
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Register use inside:
 *   r9  = pointer to current row of A (advanced by 8*n per row)
 *   r10 = i (row index)
 *   r11 = j (column index)
 *   rax = n & -4 (vector loop bound)
 *   ymm2 = 4-lane accumulator for dot(row i, y_1)
 *   ymm3 = y_2[i] broadcast to all lanes
 *   ymm4 = current 4 elements of row i of A
 *   ymm5 = temporary
 * All registers used are caller-saved; nothing is spilled.
 */
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax                   /* rax = n & -4 */
    xorl    %r10d, %r10d                /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2         /* sum = 0 */
    vbroadcastsd (%r8,%r10,8), %ymm3    /* ymm3 = y_2[i] in all lanes */
    xorl    %r11d, %r11d                /* j = 0 */

.Lvec_loop:
    cmpq    %rax, %r11                  /* j < n & -4 ? */
    jge     .Lreduce
    vmovupd (%r9,%r11,8), %ymm4         /* A[i][j..j+3] */
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5 /* A[i][j..j+3] * y_1[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2         /* accumulate dot product */
    vmulpd  %ymm3, %ymm4, %ymm5         /* A[i][j..j+3] * y_2[i] */
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5 /* + x2[j..j+3] */
    vmovupd %ymm5, (%rdx,%r11,8)        /* store x2[j..j+3] */
    addq    $4, %r11
    jmp     .Lvec_loop

.Lreduce:                               /* horizontal sum of ymm2 -> xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

.Lscalar_loop:                          /* tail columns j < n */
    cmpq    %rdi, %r11
    jge     .Lstore
    vmovsd  (%r9,%r11,8), %xmm4         /* A[i][j] */
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5 /* A[i][j] * y_1[j] */
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm3, %xmm4, %xmm5         /* A[i][j] * y_2[i] */
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5 /* + x2[j] */
    vmovsd  %xmm5, (%rdx,%r11,8)
    addq    $1, %r11
    jmp     .Lscalar_loop

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2 /* x1[i] += sum */
    vmovsd  %xmm2, (%rsi,%r10,8)
    leaq    (%r9,%rdi,8), %r9           /* next row of A */
    addq    $1, %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
