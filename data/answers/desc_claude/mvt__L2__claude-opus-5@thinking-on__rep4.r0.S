/* mvt: x1 += A*y_1 ; x2 += A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Fused single pass over the rows of A:
 *   for i in [0,n):
 *       s = 0 ; yi = y_2[i]
 *       for j in [0,n):
 *           a      = A[i*n+j]
 *           s     += a * y_1[j]
 *           x2[j] += a * yi
 *       x1[i] += s
 */

    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 4
mvt:
    pushq   %rbx

    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0 -> nothing to do */

    movq    %rdi, %rbx
    shlq    $3, %rbx                /* row stride in bytes = n*8 */

    xorq    %r10, %r10              /* i = 0 */

    .p2align 4
.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm3        /* ymm3 = y_2[i] (splat) */
    vxorpd  %ymm0, %ymm0, %ymm0             /* acc0 = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4             /* acc1 = 0 */

    xorq    %r11, %r11                      /* j = 0 */

    movq    %rdi, %rax
    subq    $8, %rax                        /* limit = n - 8 */
    js      .L4check

    .p2align 4
.L8:
    vmovupd (%r9,%r11,8), %ymm1             /* A[i][j   .. j+3] */
    vmovupd 32(%r9,%r11,8), %ymm5           /* A[i][j+4 .. j+7] */

    vmulpd  (%rcx,%r11,8), %ymm1, %ymm2     /* * y_1[j..]   */
    vmulpd  32(%rcx,%r11,8), %ymm5, %ymm6
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm4, %ymm4

    vmulpd  %ymm3, %ymm1, %ymm2             /* a * y_2[i]   */
    vmulpd  %ymm3, %ymm5, %ymm6
    vaddpd  (%rdx,%r11,8), %ymm2, %ymm2     /* += x2[j..]   */
    vaddpd  32(%rdx,%r11,8), %ymm6, %ymm6
    vmovupd %ymm2, (%rdx,%r11,8)
    vmovupd %ymm6, 32(%rdx,%r11,8)

    addq    $8, %r11
    cmpq    %rax, %r11
    jle     .L8

.L4check:
    vaddpd  %ymm4, %ymm0, %ymm0             /* merge accumulators */

    movq    %rdi, %rax
    subq    $4, %rax                        /* limit = n - 4 */
    cmpq    %rax, %r11
    jg      .Lhsum

    vmovupd (%r9,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm2
    vaddpd  (%rdx,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r11,8)
    addq    $4, %r11

.Lhsum:
    /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rdi, %r11
    jge     .Lrowend

    .p2align 4
.Ltail:
    vmovsd  (%r9,%r11,8), %xmm1             /* a = A[i][j] */
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm1, %xmm2
    vaddsd  (%rdx,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Ltail

.Lrowend:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0     /* x1[i] += s */
    vmovsd  %xmm0, (%rsi,%r10,8)

    addq    %rbx, %r9                       /* next row of A */
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
