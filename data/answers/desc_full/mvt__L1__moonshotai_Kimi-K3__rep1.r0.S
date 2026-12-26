/* mvt: x1 += A * y_1 ; x2 += A^T * y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * System V ABI:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Strategy (single pass over A, row by row):
 *   for each row i:
 *       x1[i] += dot(row_i, y_1)          (vector dot product)
 *       x2   += y_2[i] * row_i            (vector axpy, handles A^T * y_2)
 */

    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %r11
    shlq    $3, %r11                    /* r11 = row stride in bytes = 8*n  */
    movq    %rdi, %r12
    andq    $-8, %r12                   /* r12 = n rounded down to mult of 8 */
    movq    %r9, %r10                   /* r10 = pointer to current row of A */
    xorl    %eax, %eax                  /* rax = i = 0                      */

.Lrow_loop:
    vbroadcastsd (%r8,%rax,8), %ymm5    /* ymm5 = y_2[i] in all 4 lanes      */
    vxorpd  %ymm0, %ymm0, %ymm0         /* dot product accumulators           */
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %ebx, %ebx                  /* rbx = j = 0                       */

    /* ---- vector loop: 8 columns of the row per iteration ---- */
    cmpq    %r12, %rbx
    jae     .Lreduce
.Lvec8:
    vmovupd  0(%r10,%rbx,8), %ymm2      /* A[i][j .. j+3]   */
    vmovupd 32(%r10,%rbx,8), %ymm3      /* A[i][j+4 .. j+7] */

    vmulpd   0(%rcx,%rbx,8), %ymm2, %ymm4       /* accumulate dot with y_1   */
    vaddpd   %ymm4, %ymm0, %ymm0
    vmulpd  32(%rcx,%rbx,8), %ymm3, %ymm4
    vaddpd   %ymm4, %ymm1, %ymm1

    vmulpd   %ymm5, %ymm2, %ymm4                /* x2[j..] += y_2[i]*A[i][j..] */
    vaddpd   0(%rdx,%rbx,8), %ymm4, %ymm4
    vmovupd  %ymm4, 0(%rdx,%rbx,8)
    vmulpd   %ymm5, %ymm3, %ymm4
    vaddpd  32(%rdx,%rbx,8), %ymm4, %ymm4
    vmovupd  %ymm4, 32(%rdx,%rbx,8)

    addq    $8, %rbx
    cmpq    %r12, %rbx
    jb      .Lvec8

.Lreduce:
    /* horizontal sum of ymm0+ymm1 -> xmm0 (low double) */
    vaddpd        %ymm1, %ymm0, %ymm0
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0
    vunpckhpd     %xmm0, %xmm0, %xmm1
    vaddsd        %xmm1, %xmm0, %xmm0

    /* ---- scalar tail: remaining j in [n&~8, n) ---- */
.Ltail:
    cmpq    %rdi, %rbx
    jae     .Ltail_done
    vmovsd  (%r10,%rbx,8), %xmm2        /* a = A[i][j]           */
    vmulsd  (%rcx,%rbx,8), %xmm2, %xmm3 /* dot += a * y_1[j]     */
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm2, %xmm3         /* x2[j] += a * y_2[i]   */
    vaddsd  (%rdx,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rbx,8)
    incq    %rbx
    jmp     .Ltail
.Ltail_done:

    /* x1[i] += computed row dot product */
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)

    addq    %r11, %r10                  /* advance to next row of A */
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
