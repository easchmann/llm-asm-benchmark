/* call-id: 679668 */
/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   x1 += A   * y_1
 *   x2 += A^T * y_2
 *
 * Fused into one pass over A:
 *   for i: { x1[i] += dot(A[i][:], y_1);  x2[:] += A[i][:] * y_2[i]; }
 *
 * Register usage:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2
 *   r9  = row stride in bytes (n*8)
 *   r10 = i, r11 = &A[i*n], rax = j
 *   rbx = n-8 limit, r12 = n-4 limit
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %r9, %r11               /* r11 = A (row pointer)            */
    leaq    0(,%rdi,8), %r9         /* r9  = n*8 = row stride in bytes  */

    leaq    -8(%rdi), %rbx          /* limit for 8-wide inner loop      */
    leaq    -4(%rdi), %r12          /* limit for 4-wide inner loop      */

    xorl    %r10d, %r10d            /* i = 0                            */

.Lrow:
    vxorpd  %xmm0, %xmm0, %xmm0     /* dot accumulator 0 (ymm0)         */
    vxorpd  %xmm5, %xmm5, %xmm5     /* dot accumulator 1 (ymm5)         */
    vbroadcastsd (%r8,%r10,8), %ymm1 /* y_2[i] broadcast                */
    xorl    %eax, %eax              /* j = 0                            */

    cmpq    %rbx, %rax
    jg      .Lchk4

/* ---- 8 doubles per iteration ---- */
.L8:
    vmovupd (%r11,%rax,8), %ymm2            /* A[i][j .. j+3]           */
    vmovupd 32(%r11,%rax,8), %ymm3          /* A[i][j+4 .. j+7]         */

    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4     /* * y_1                    */
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  32(%rcx,%rax,8), %ymm3, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2             /* * y_2[i]                 */
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, 32(%rdx,%rax,8)

    addq    $8, %rax
    cmpq    %rbx, %rax
    jle     .L8

.Lchk4:
    cmpq    %r12, %rax
    jg      .Lhsum

/* ---- 4 doubles per iteration ---- */
.L4:
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %r12, %rax
    jle     .L4

/* ---- horizontal sum of the two ymm accumulators ---- */
.Lhsum:
    vaddpd  %ymm5, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     /* xmm0 = partial dot product       */

/* ---- scalar remainder ---- */
    cmpq    %rdi, %rax
    jge     .Lstore
.Lscalar:
    vmovsd  (%r11,%rax,8), %xmm2            /* A[i][j]                  */
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm3     /* * y_1[j]                 */
    vaddsd  %xmm3, %xmm0, %xmm0

    vmulsd  %xmm1, %xmm2, %xmm2             /* * y_2[i]                 */
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0     /* x1[i] += dot             */
    vmovsd  %xmm0, (%rsi,%r10,8)

    addq    %r9, %r11               /* advance to next row of A         */
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
