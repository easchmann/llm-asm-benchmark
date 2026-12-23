/*
 * void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 *
 * Computes: y = alpha * A * x + beta * B x
 *
 * A and B are n x n row-major matrices; x and y are length-n vectors.
 * For each row i the two dot products
 *     dotA = sum_j A[i][j] * x[j]
 *     dotB = sum_j B[i][j] * x[j]
 * are accumulated in parallel (4-wide AVX with a scalar tail), and
 *     y[i] = alpha * dotA + beta * dotB
 * is stored.  'tmp' does not need to be touched since both products are
 * computed in a single pass.
 *
 * System V AMD64 arguments:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
 *   rcx = tmp, r8 = x, r9 = y
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Load integer arguments */
    movq    %rdi, %rbx              /* rbx = n                          */
    movq    %rsi, %r12              /* r12 = A (current row base)      */
    movq    %rdx, %r13              /* r13 = B (current row base)      */
    movq    %r8,  %r14              /* r14 = x                          */
    movq    %r9,  %r15              /* r15 = y (current output)        */

    /* Keep alpha/beta in scratch xmm registers */
    vmovaps %xmm0, %xmm6            /* xmm6 = alpha                    */
    vmovaps %xmm1, %xmm7            /* xmm7 = beta                     */

    xorl    %r10d, %r10d            /* r10 = i = 0                     */

.Louter:
    /* Zero accumulators for row i */
    vpxor   %ymm0, %ymm0, %ymm0     /* accA (4 partial sums)           */
    vpxor   %ymm1, %ymm1, %ymm1     /* accB (4 partial sums)           */

    xorl    %eax, %eax              /* rax = j = 0                     */
    movq    %rbx, %r11
    andq    $-4, %r11               /* r11 = n rounded down to mult. 4 */

    /* ---- vector body: j in [0, n & ~3) ---- */
.Lvec:
    cmpq    %r11, %rax
    jae     .Ltail
    vmovupd (%r12,%rax,8), %ymm2    /* A[i][j..j+3]                    */
    vmovupd (%r14,%rax,8), %ymm3    /* x[j..j+3]                       */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     /* accA += x * Arow                */
    vmovupd (%r13,%rax,8), %ymm2    /* B[i][j..j+3]                    */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     /* accB += x * Brow                */
    addq    $4, %rax
    jmp     .Lvec

    /* ---- scalar tail: up to 3 remaining elements ---- */
.Ltail:
    cmpq    %rbx, %rax
    jae     .Lhsum
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  (%r14,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     /* accA += x[j] * A[i][j]          */
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  (%r14,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     /* accB += x[j] * B[i][j]          */
    incq    %rax
    jmp     .Ltail

    /* ---- horizontal reduction of the 4-lane accumulators ---- */
.Lhsum:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0     /* [a0+a2, a1+a3]                  */
    vhaddpd %xmm0, %xmm0, %xmm0     /* low lane = total sum            */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* ---- y[i] = alpha*dotA + beta*dotB ---- */
    vmulsd  %xmm0, %xmm6, %xmm0     /* xmm0 = alpha * dotA             */
    vmulsd  %xmm1, %xmm7, %xmm1     /* xmm1 = beta  * dotB             */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)
    addq    $8, %r15

    /* Advance row bases by one row (n doubles each) */
    leaq    (%r12,%rbx,8), %r12
    leaq    (%r13,%rbx,8), %r13

    incq    %r10
    cmpq    %rbx, %r10
    jb      .Louter

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret

    .size   gesummv, .-gesummv
