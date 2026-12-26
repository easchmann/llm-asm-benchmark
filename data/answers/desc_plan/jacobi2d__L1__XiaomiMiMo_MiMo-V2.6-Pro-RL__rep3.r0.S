/* ---------------------------------------------------------------------
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Matrices are n x n, row-major: X(i,j) = X_base + 8*i*n + 8*j.
 * Each timestep performs two half steps:
 *      B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *      A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 * for 1 <= i,j <= n-2 (borders are fixed boundary values).
 * ------------------------------------------------------------------*/

        .file   "jacobi2d.S"

        .text

/* ---------------------------------------------------------------------
 * SWEEP src, dst
 *
 * One half step: dst <- f(src), interior points only.
 *
 * Live-in registers (preserved):  rsi = n, rdx, rcx, r12 = 8*n,
 * r15 = -8*n, rbx = remaining timesteps, ymm8 = {0.2,0.2,0.2,0.2}.
 *
 * Used inside: r10 = src row i, r14 = dst row i, r13 = rows left,
 * r11 = &src[i][j], rdi = &dst[i][j], r9 = vector bound,
 * r8 = last column bound, ymm0..ymm5 / xmm0.
 * ------------------------------------------------------------------*/

        .macro  SWEEP   src, dst

        movq    \src, %r10              /* r10 = src + stride  -> row i = 1 */
        addq    %r12, %r10
        movq    \dst, %r14              /* r14 = dst + stride  -> row i = 1 */
        addq    %r12, %r14
        movq    %rsi, %r13
        subq    $2, %r13                /* r13 = n-2 interior rows */

        .p2align 4
.Lrow\@:
        /* r9 = src_row + 8*(n-5) : last column index for a 4-wide vector */
        leaq    -40(%r10,%r12), %r9
        /* r8 = src_row + 8*(n-2) : last interior column */
        leaq    -16(%r10,%r12), %r8
        leaq    8(%r10), %r11           /* src[i][1] */
        leaq    8(%r14), %rdi           /* dst[i][1] */

        cmpq    %r9, %r11               /* vector loop runs iff j <= n-5 */
        ja      .Ltail\@

        .p2align 4
.Lvec\@:
        /* centres j..j+3 */
        vmovupd -8(%r11), %ymm1         /* src[i][j-1 .. j+2]   (left)    */
        vmovupd (%r11),   %ymm2         /* src[i][j   .. j+3]   (centre)  */
        vmovupd 8(%r11),  %ymm3         /* src[i][j+1 .. j+4]   (right)   */
        vmovupd (%r11,%r12,1), %ymm4    /* src[i+1][j .. j+3]   (down)    */
        vmovupd (%r11,%r15,1), %ymm5    /* src[i-1][j .. j+3]   (up)      */
        vaddpd  %ymm1, %ymm2, %ymm0     /* centre + left                 */
        vaddpd  %ymm3, %ymm0, %ymm0     /* + right                       */
        vaddpd  %ymm4, %ymm0, %ymm0     /* + down  (src[i+1][j])         */
        vaddpd  %ymm5, %ymm0, %ymm0     /* + up    (src[i-1][j])         */
        vmulpd  %ymm8, %ymm0, %ymm0     /* * 0.2                         */
        vmovupd %ymm0, (%rdi)           /* dst[i][j .. j+3]              */
        addq    $32, %r11
        addq    $32, %rdi
        cmpq    %r9, %r11
        jbe     .Lvec\@

.Ltail\@:
        cmpq    %r8, %r11               /* scalar loop runs iff j <= n-2 */
        ja      .Lrowend\@
.Lsc\@:
        vmovsd  (%r11), %xmm0           /* src[i][j]                     */
        vaddsd  -8(%r11), %xmm0, %xmm0  /* + src[i][j-1]                 */
        vaddsd  8(%r11),  %xmm0, %xmm0  /* + src[i][j+1]                 */
        vaddsd  (%r11,%r12,1), %xmm0, %xmm0 /* + src[i+1][j]             */
        vaddsd  (%r11,%r15,1), %xmm0, %xmm0 /* + src[i-1][j]             */
        vmulsd  %xmm8, %xmm0, %xmm0     /* * 0.2                         */
        vmovsd  %xmm0, (%rdi)           /* dst[i][j]                     */
        addq    $8, %r11
        addq    $8, %rdi
        cmpq    %r8, %r11
        jbe     .Lsc\@

.Lrowend\@:
        addq    %r12, %r10              /* next source row               */
        addq    %r12, %r14              /* next destination row          */
        decq    %r13
        jnz     .Lrow\@

        .endm

/* ---------------------------------------------------------------------
 * jacobi2d
 * ------------------------------------------------------------------*/

        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        cmpq    $1, %rdi                /* tsteps < 1 -> nothing to do   */
        jl      .Lout
        cmpq    $3, %rsi                /* n < 3     -> no interior      */
        jl      .Lout

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = timesteps left          */
        leaq    (,%rsi,8), %r12         /* r12 = 8*n  (row stride, bytes)*/
        movq    %r12, %r15
        negq    %r15                    /* r15 = -8*n                    */
        vmovupd .LC0(%rip), %ymm8       /* ymm8 = {0.2 x 4}              */

        .p2align 4
.Ltstep:
        SWEEP   %rdx, %rcx              /* B <- f(A) over the interior   */
        SWEEP   %rcx, %rdx              /* A <- f(B) over the interior   */
        decq    %rbx
        jnz     .Ltstep

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
.Lout:
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  32
.LC0:
        .double 0.2
        .double 0.2
        .double 0.2
        .double 0.2

        .section .note.GNU-stack,"",@progbits
