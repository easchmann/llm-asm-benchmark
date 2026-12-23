/* mvt: x1 += A*y_1 ; x2 += A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n
 * rsi = x1
 * rdx = x2
 * rcx = y_1
 * r8  = y_2
 * r9  = A
 */

    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 4

mvt:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10          /* n */
    movq    %r9,  %r11          /* A row pointer (advances by n*8) */
    xorq    %r12, %r12          /* i = 0 */

    movq    %r10, %r13
    shlq    $3,   %r13          /* row stride in bytes = n*8 */

    /* vector tail bookkeeping: nv = n & ~3 (elements handled 4-wide) */
    movq    %r10, %r14
    andq    $-4,  %r14          /* nv */

.Lrow_loop:
    /* --- broadcast y_2[i] --- */
    vbroadcastsd (%r8,%r12,8), %ymm3     /* ymm3 = y2i x4 */

    vxorpd  %ymm0, %ymm0, %ymm0          /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1          /* acc1 */

    xorq    %rbx, %rbx                   /* j = 0 */

    /* ---- main 8-wide unrolled body ---- */
    movq    %r10, %rbp
    andq    $-8,  %rbp                   /* n8 = n & ~7 */
    testq   %rbp, %rbp
    je      .Lv4_head

.Lv8_loop:
    vmovupd (%r11,%rbx,8),    %ymm4      /* A[i][j..j+3] */
    vmovupd 32(%r11,%rbx,8),  %ymm5      /* A[i][j+4..j+7] */

    /* dot product with y_1 */
    vmovupd (%rcx,%rbx,8),    %ymm6
    vmovupd 32(%rcx,%rbx,8),  %ymm7
    vmulpd  %ymm6, %ymm4, %ymm6
    vmulpd  %ymm7, %ymm5, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1

    /* x2[j..] += y2i * A[i][j..] */
    vmovupd (%rdx,%rbx,8),    %ymm8
    vmovupd 32(%rdx,%rbx,8),  %ymm9
    vmulpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm9, %ymm9
    vmovupd %ymm8, (%rdx,%rbx,8)
    vmovupd %ymm9, 32(%rdx,%rbx,8)

    addq    $8,   %rbx
    cmpq    %rbp, %rbx
    jb      .Lv8_loop

.Lv4_head:
    /* ---- 4-wide body for remaining up to nv ---- */
    cmpq    %r14, %rbx
    jae     .Lscalar_head

.Lv4_loop:
    vmovupd (%r11,%rbx,8),    %ymm4
    vmovupd (%rcx,%rbx,8),    %ymm6
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmovupd (%rdx,%rbx,8),    %ymm8
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm8, %ymm8
    vmovupd %ymm8, (%rdx,%rbx,8)

    addq    $4,   %rbx
    cmpq    %r14, %rbx
    jb      .Lv4_loop

.Lscalar_head:
    /* horizontal reduce ymm0 + ymm1 -> xmm0 scalar */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0          /* xmm0[0] = row dot */

    /* scalar tail */
    cmpq    %r10, %rbx
    jae     .Lrow_store

.Lscalar_loop:
    vmovsd  (%r11,%rbx,8), %xmm4         /* a = A[i][j] */
    vmovsd  (%rcx,%rbx,8), %xmm6         /* y_1[j] */
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0

    vmovsd  (%rdx,%rbx,8), %xmm8
    vmulsd  %xmm3, %xmm4, %xmm4          /* a * y2i (low lane) */
    vaddsd  %xmm4, %xmm8, %xmm8
    vmovsd  %xmm8, (%rdx,%rbx,8)

    incq    %rbx
    cmpq    %r10, %rbx
    jb      .Lscalar_loop

.Lrow_store:
    /* x1[i] += dot */
    vaddsd  (%rsi,%r12,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r12,8)

    addq    %r13, %r11                   /* A += n*8 */
    incq    %r12
    cmpq    %r10, %r12
    jb      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
