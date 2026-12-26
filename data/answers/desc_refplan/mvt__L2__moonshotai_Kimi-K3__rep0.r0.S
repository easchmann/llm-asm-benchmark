/* mvt: x1 = x1 + A*y_1, x2 = x2 + A^T*y_2
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 * n = rdi, x1 = rsi, x2 = rdx, y_1 = rcx, y_2 = r8, A = r9
 */
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax                   /* rax = n & -4 (vector limit)   */
    xorl    %r10d, %r10d                /* i = 0                         */

.Lrow_loop:
    cmpq    %rdi, %r10                  /* i < n ?                       */
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2         /* dot-product accumulator       */
    vbroadcastsd (%r8,%r10,8), %ymm3    /* ymm3 = y_2[i] in all lanes    */

    xorl    %r11d, %r11d                /* j = 0                         */
.Lvec_loop:
    cmpq    %rax, %r11                  /* j < n & -4 ?                  */
    jge     .Lvec_done

    vmovupd (%r9,%r11,8), %ymm4         /* A[i][j..j+3]                  */
    vmovupd (%rcx,%r11,8), %ymm5        /* y_1[j..j+3]                   */
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2         /* acc += A[i][j..] * y_1[j..]   */

    vmovupd (%rdx,%r11,8), %ymm5        /* x2[j..j+3]                    */
    vmulpd  %ymm3, %ymm4, %ymm4         /* A[i][j..] * y_2[i]            */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)        /* x2[j..] += A[i][j..] * y_2[i] */

    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:

    /* reduce ymm2 to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2         /* [l0+l2, l1+l3]                */
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2         /* low lane = full sum           */

.Lscalar_loop:
    cmpq    %rdi, %r11                  /* j < n ?                       */
    jge     .Lscalar_done

    vmovsd  (%r9,%r11,8), %xmm4         /* A[i][j]                       */
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2         /* acc += A[i][j] * y_1[j]       */

    vmulsd  %xmm3, %xmm4, %xmm4         /* A[i][j] * y_2[i]              */
    vmovsd  (%rdx,%r11,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r11,8)        /* x2[j] += A[i][j] * y_2[i]     */

    incq    %r11
    jmp     .Lscalar_loop
.Lscalar_done:

    vmovsd  (%rsi,%r10,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r10,8)        /* x1[i] += sum                  */

    leaq    (%r9,%rdi,8), %r9           /* advance A row pointer by 8*n  */
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
