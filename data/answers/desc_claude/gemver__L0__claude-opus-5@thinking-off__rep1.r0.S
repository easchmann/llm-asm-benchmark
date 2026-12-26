/* gemver - x86-64 / AVX2 (AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 */

    .text
    .globl  gemver
    .type   gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r12          /* w */
    movq    24(%rbp), %r13          /* x */
    movq    32(%rbp), %r14          /* y */
    movq    40(%rbp), %r15          /* z */

    movq    %rdi, %rbx              /* n */
    testq   %rbx, %rbx
    jle     .Lepilogue

    vmovapd %xmm0, %xmm14           /* alpha (scalar) */
    vmovapd %xmm1, %xmm15           /* beta  (scalar) */

    leaq    (,%rbx,8), %r11         /* row stride in bytes */

/* =====================================================================
 * Phase 1 fused with Phase 2.
 *
 *   for r in [0,n):
 *       A[r][j] += u1[r]*v1[j] + u2[r]*v2[j]        (all j)
 *       t = beta * y[r]
 *       x[j] += t * A[r][j]                         (all j)
 *
 * Row r of A is completely updated before it is consumed, and each
 * x[i] accumulates the same set of terms as the reference loops, so
 * the fusion is value-exact (same addition order per x[i]).
 * ===================================================================== */

    xorq    %r10, %r10              /* r = 0 */
    movq    %rsi, %rax              /* rax = &A[0][0] */

.Lrow12:
    vbroadcastsd (%rdx,%r10,8), %ymm0       /* u1[r] */
    vbroadcastsd (%r8,%r10,8), %ymm1        /* u2[r] */
    vmovsd  (%r14,%r10,8), %xmm2            /* y[r] */
    vmulsd  %xmm15, %xmm2, %xmm2            /* beta*y[r] */
    vbroadcastsd %xmm2, %ymm2

    xorq    %rdi, %rdi                      /* j = 0 */

    movq    %rbx, %rsi                      /* rsi = scratch: n - 3 */
    subq    $3, %rsi
    jle     .Lrow12_tail

.Lrow12_v4:
    vmovupd (%rax,%rdi,8), %ymm3            /* A[r][j..j+3] */
    vmovupd (%rcx,%rdi,8), %ymm4            /* v1[j..] */
    vmovupd (%r9,%rdi,8), %ymm5             /* v2[j..] */
    vfmadd231pd %ymm0, %ymm4, %ymm3         /* += u1[r]*v1 */
    vfmadd231pd %ymm1, %ymm5, %ymm3         /* += u2[r]*v2 */
    vmovupd %ymm3, (%rax,%rdi,8)            /* store updated A */
    vmovupd (%r13,%rdi,8), %ymm6            /* x[j..] */
    vfmadd231pd %ymm2, %ymm3, %ymm6         /* x += (beta*y[r])*A */
    vmovupd %ymm6, (%r13,%rdi,8)
    addq    $4, %rdi
    cmpq    %rsi, %rdi
    jl      .Lrow12_v4

.Lrow12_tail:
    cmpq    %rbx, %rdi
    jge     .Lrow12_next
.Lrow12_s1:
    vmovsd  (%rax,%rdi,8), %xmm3
    vmovsd  (%rcx,%rdi,8), %xmm4
    vmovsd  (%r9,%rdi,8), %xmm5
    vfmadd231sd %xmm0, %xmm4, %xmm3
    vfmadd231sd %xmm1, %xmm5, %xmm3
    vmovsd  %xmm3, (%rax,%rdi,8)
    vmovsd  (%r13,%rdi,8), %xmm6
    vfmadd231sd %xmm2, %xmm3, %xmm6
    vmovsd  %xmm6, (%r13,%rdi,8)
    addq    $1, %rdi
    cmpq    %rbx, %rdi
    jl      .Lrow12_s1

.Lrow12_next:
    addq    %r11, %rax                      /* next row of A */
    addq    $1, %r10
    cmpq    %rbx, %r10
    jl      .Lrow12

/* =====================================================================
 * Phase 3:  x[i] += z[i]
 * ===================================================================== */

    xorq    %rdi, %rdi
    movq    %rbx, %rsi
    subq    $3, %rsi
    jle     .Lp3_tail

.Lp3_v4:
    vmovupd (%r13,%rdi,8), %ymm0
    vmovupd (%r15,%rdi,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rdi,8)
    addq    $4, %rdi
    cmpq    %rsi, %rdi
    jl      .Lp3_v4

.Lp3_tail:
    cmpq    %rbx, %rdi
    jge     .Lphase4
.Lp3_s1:
    vmovsd  (%r13,%rdi,8), %xmm0
    vmovsd  (%r15,%rdi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rdi,8)
    addq    $1, %rdi
    cmpq    %rbx, %rdi
    jl      .Lp3_s1

/* =====================================================================
 * Phase 4:  w[i] += alpha * sum_j A[i][j] * x[j]
 *
 * The reference accumulates  w[i] = w[i] + alpha*A[i][j]*x[j]  term by
 * term in increasing j, so we must not reassociate the sum.  Hence a
 * strictly sequential scalar accumulation is used for the row dot
 * product, scaling each term by alpha exactly as written.
 * ===================================================================== */

.Lphase4:
    /* reload A base: rax currently points one row past the end */
    movq    %r11, %rsi
    imulq   %rbx, %rsi                      /* n*n*8 */
    subq    %rsi, %rax                      /* rax = &A[0][0] */

    xorq    %r10, %r10                      /* i = 0 */

.Lp4_row:
    vmovsd  (%r12,%r10,8), %xmm0            /* acc = w[i] */
    xorq    %rdi, %rdi                      /* j = 0 */

    movq    %rbx, %rsi
    subq    $3, %rsi
    jle     .Lp4_tail

.Lp4_u4:
    /* four sequential FMAs:  acc += (alpha*A[i][j]) * x[j]
       computed as alpha*A then *x to mirror alpha*A[i][j]*x[j]. */
    vmulsd  (%rax,%rdi,8), %xmm14, %xmm1
    vmovsd  (%r13,%rdi,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    vmulsd  8(%rax,%rdi,8), %xmm14, %xmm1
    vmovsd  8(%r13,%rdi,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    vmulsd  16(%rax,%rdi,8), %xmm14, %xmm1
    vmovsd  16(%r13,%rdi,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    vmulsd  24(%rax,%rdi,8), %xmm14, %xmm1
    vmovsd  24(%r13,%rdi,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    addq    $4, %rdi
    cmpq    %rsi, %rdi
    jl      .Lp4_u4

.Lp4_tail:
    cmpq    %rbx, %rdi
    jge     .Lp4_store
.Lp4_s1:
    vmulsd  (%rax,%rdi,8), %xmm14, %xmm1
    vmovsd  (%r13,%rdi,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    addq    $1, %rdi
    cmpq    %rbx, %rdi
    jl      .Lp4_s1

.Lp4_store:
    vmovsd  %xmm0, (%r12,%r10,8)            /* w[i] = acc */
    addq    %r11, %rax                      /* next row */
    addq    $1, %r10
    cmpq    %rbx, %r10
    jl      .Lp4_row

.Lepilogue:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemver, .-gemver
