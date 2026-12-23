    .text
    .globl  gesummv
    .type   gesummv, @function

/* void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * n     -> rdi
 * alpha -> xmm0
 * beta  -> xmm1
 * A     -> rsi
 * B     -> rdx
 * tmp   -> rcx
 * x     -> r8
 * y     -> r9
 *
 * For each row i:
 *   s1 = sum_j A[i][j]*x[j]
 *   s2 = sum_j B[i][j]*x[j]
 *   y[i] = alpha*s1 + beta*s2
 * Both dot products are accumulated in a single pass over the row so that
 * x[] is loaded only once per 4 elements.
 */
gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do */

    movq    %rdi, %r10
    shlq    $3, %r10                /* r10 = 8*n : row stride in bytes */

    movq    %rdi, %rbx
    andq    $-4, %rbx
    shlq    $3, %rbx                /* rbx = 8*(n & ~3): vector part bytes */

    movq    %rsi, %r12              /* r12 = &A[i][0] */
    movq    %rdx, %r13              /* r13 = &B[i][0] */
    movq    %r9,  %r14              /* r14 = y */
    movq    %rcx, %r15              /* r15 = tmp */
    xorq    %r11, %r11              /* i = 0 */

.Lrow:
    vxorpd  %xmm2, %xmm2, %xmm2     /* accumulator for A.x (full ymm2 zeroed) */
    vxorpd  %xmm3, %xmm3, %xmm3     /* accumulator for B.x (full ymm3 zeroed) */
    xorq    %rax, %rax              /* byte offset into the row = 8*j */

    cmpq    %rbx, %rax
    jae     .Lred

.Lvec:
    vmovupd (%r8,%rax),  %ymm5      /* x[j..j+3]      */
    vmovupd (%r12,%rax), %ymm6      /* A[i][j..j+3]   */
    vmovupd (%r13,%rax), %ymm7      /* B[i][j..j+3]   */
    vmulpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $32, %rax
    cmpq    %rbx, %rax
    jb      .Lvec

.Lred:
    /* horizontal reduction of both 4-wide accumulators */
    vextractf128 $1, %ymm2, %xmm6
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm6, %xmm2, %xmm2
    vaddpd  %xmm7, %xmm3, %xmm3
    vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[0] = s1 */
    vhaddpd %xmm3, %xmm3, %xmm3     /* xmm3[0] = s2 */

    cmpq    %r10, %rax
    jae     .Lfin

.Ltail:
    vmovsd  (%r8,%rax),  %xmm5
    vmovsd  (%r12,%rax), %xmm6
    vmovsd  (%r13,%rax), %xmm7
    vmulsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm2, %xmm2
    vaddsd  %xmm7, %xmm3, %xmm3
    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .Ltail

.Lfin:
    vmovsd  %xmm2, (%r15,%r11,8)    /* tmp[i] = (A x)[i] */
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * s1 */
    vmulsd  %xmm1, %xmm3, %xmm3     /* beta  * s2 */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r11,8)    /* y[i] */

    addq    %r10, %r12              /* advance to next row of A */
    addq    %r10, %r13              /* advance to next row of B */
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lrow

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
