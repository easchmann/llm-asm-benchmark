/* void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * x1[i] += sum_j A[i][j] * y_1[j]      (A * y_1)
 * x2[j] += sum_i A[i][j] * y_2[i]      (A^T * y_2)
 *
 * System V AMD64: n in %rdi, x1 in %rsi, x2 in %rdx, y_1 in %rcx,
 *                 y_2 in %r8, A in %r9.
 *
 * Register usage:
 *   %r9  pointer to current row of A (A + 8*n*i), advanced by 8*n per row
 *   %r10 row index i
 *   %r11 column index j
 *   %rax n & -4  (vector limit for the column loop)
 *   %ymm2 dot-product accumulator (row i . y_1) / scalar tail accumulator
 *   %ymm3 y_2[i] broadcast
 *   %xmm0, %xmm1, %xmm4, %xmm5 temporaries
 */
    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 4
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax              /* %rax = n & -4 : vector part limit */
    xorl    %r10d, %r10d           /* i = 0 */

.Lrow_loop:
    /* --- clear accumulator, broadcast y_2[i] --- */
    vxorps  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r8,%r10,8), %ymm3

    /* --- vector part: j = 0 .. (n & -4), step 4 --- */
    xorl    %r11d, %r11d
.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_done
    vmovups (%r9,%r11,8), %ymm0            /* a = A[i][j..j+3]               */
    vmulpd  (%rcx,%r11,8), %ymm0, %ymm4    /* a * y_1[j..j+3]                */
    vaddpd  %ymm4, %ymm2, %ymm2            /* acc += ...                     */
    vmulpd  %ymm3, %ymm0, %ymm5            /* a * y_2[i]                     */
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm0    /* x2[j..j+3] + ...               */
    vmovups %ymm0, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:
    /* --- reduce %ymm2 to a scalar in %xmm1 lane 0 --- */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1            /* low double = full dot product  */
    vxorps  %xmm2, %xmm2, %xmm2            /* restart accumulator for tail   */

    /* --- scalar part: j = (n & -4) .. n-1 --- */
.Lscl_loop:
    cmpq    %rdi, %r11
    jae     .Lscl_done
    vmovsd  (%r9,%r11,8), %xmm4            /* a = A[i][j]                    */
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm4    /* a * y_1[j]                     */
    vaddsd  %xmm4, %xmm2, %xmm2            /* sum += ...                     */
    vmovsd  (%r9,%r11,8), %xmm5            /* a = A[i][j]                    */
    vmulsd  %xmm3, %xmm5, %xmm5            /* a * y_2[i]                     */
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5    /* x2[j] + ...                    */
    vmovsd  %xmm5, (%rdx,%r11,8)
    incq    %r11
    jmp     .Lscl_loop
.Lscl_done:
    /* --- x1[i] += (vector dot) + (scalar tail dot) --- */
    vmovsd  (%rsi,%r10,8), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    /* --- advance row pointer by 8*n, next row --- */
    leaq    (,%rdi,8), %r11
    addq    %r11, %r9
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
    .size   mvt, . - mvt
