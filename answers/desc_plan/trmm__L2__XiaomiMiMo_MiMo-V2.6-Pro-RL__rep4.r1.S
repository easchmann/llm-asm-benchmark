/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes  B := alpha * A^T * B   in place.
 *
 *   A : m x m, row-major, unit lower triangular
 *       (only the strictly lower entries A[k][i], k > i, are read;
 *        the diagonal is implicitly 1, everything else is ignored)
 *   B : m x n, row-major, overwritten with the result
 *
 * Method
 *   pass 1 :  B[r][j] := alpha * B[r][j]        (one contiguous sweep)
 *   pass 2 :  for k = 1 .. m-1
 *                for i = 0 .. k-1
 *                   B[i][j] += A[k][i] * B[k][j]   for all j
 *
 *   In pass 2 row k is used as a source only in outer iteration k and is
 *   written (as destination) only from outer iteration k+1 on, so every
 *   source row still holds alpha*B_in while it is consumed:
 *   B[i] = alpha*(B_in[i] + sum_{k>i} A[k][i] * B_in[k]) = alpha*(A^T B)[i].
 *
 * x86-64 System V:  m in rdi, n in rsi, alpha in xmm0, A in rdx, B in rcx.
 * Uses SSE2 / AVX / AVX2 only (no AVX-512), 256-bit lanes = 4 doubles.
 * Leaf function: no calls, no stack arguments.
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- strides / loop bounds (rdi = m, rsi = n) ---- */
        leaq    (,%rdi,8), %r12         /* r12 = 8*m : row length of A           */
        leaq    (,%rsi,8), %r13         /* r13 = 8*n : row length of B           */
        movq    %rsi, %rbx
        shrq    $2, %rbx                /* rbx = n/4  : 4-wide chunks per row    */
        movq    %rsi, %r10
        andq    $3, %r10                /* r10 = n&3  : scalar tail length (0..3)*/

        vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha, alpha, alpha, alpha     */

        /* ==================================================================
         * pass 1 : B := alpha * B   (m*n elements, one contiguous sweep)
         * ================================================================== */
        movq    %rdi, %rax
        imulq   %rsi, %rax              /* rax = m*n                             */
        movq    %rax, %r11
        shrq    $2, %r11                /* r11 = number of 4-wide chunks         */
        andq    $3, %rax                /* rax = leftover elements at end (0..3) */
        movq    %rcx, %r8               /* r8  = running pointer into B          */
        testq   %r11, %r11
        je      .Lscale_tail
        .p2align 4
.Lscale_vec:
        vmulpd  (%r8), %ymm0, %ymm1
        vmovupd %ymm1, (%r8)
        addq    $32, %r8
        decq    %r11
        jnz     .Lscale_vec
.Lscale_tail:
        testb   $2, %al                 /* 2 leftover doubles ?                  */
        je      .Lscale_one
        vmulpd  (%r8), %xmm0, %xmm1
        vmovupd %xmm1, (%r8)
        addq    $16, %r8
.Lscale_one:
        testb   $1, %al                 /* 1 leftover double ?                   */
        je      .Lscale_end
        vmulsd  (%r8), %xmm0, %xmm1
        vmovsd  %xmm1, (%r8)
.Lscale_end:

        /* ==================================================================
         * pass 2 : for k = 1 .. m-1:
         *             for i = 0 .. k-1:
         *                B[i][j] += A[k][i] * B[k][j]   (all j)
         * ================================================================== */
        subq    $1, %rdi                /* rdi = m-1 outer iterations            */
        je      .Ldone                  /* m == 1 : pass 1 was the whole job     */
        leaq    (%rdx, %r12), %r14      /* r14 = arow = &A[1][0]                 */
        leaq    (%rcx, %r13), %r15      /* r15 = brow = &B[1][0]                 */

.Lkloop:
        movq    %rcx, %r8               /* dst  = &B[0][0]                       */
        movq    %r14, %r9               /* cptr = &A[k][0]  (walks the row k)    */
.Liloop:
        vbroadcastsd (%r9), %ymm3       /* ymm3 = A[k][i] in all 4 lanes         */
        movq    %r15, %r11              /* src  = &B[k][0]                       */
        movq    %rbx, %rax
        shrq    $1, %rax                /* pairs of 4-wide chunks                */
        testq   %rax, %rax
        je      .Lj_odd
        .p2align 4
.Lj_pair:
        vmovupd  0(%r8), %ymm1
        vmovupd 32(%r8), %ymm4
        vmulpd   0(%r11), %ymm3, %ymm2
        vmulpd  32(%r11), %ymm3, %ymm5
        vaddpd   %ymm2, %ymm1, %ymm1
        vaddpd   %ymm5, %ymm4, %ymm4
        vmovupd  %ymm1,  0(%r8)
        vmovupd  %ymm4, 32(%r8)
        addq    $64, %r8
        addq    $64, %r11
        decq    %rax
        jnz     .Lj_pair
.Lj_odd:
        testb   $1, %bl                 /* odd number of 4-wide chunks ?         */
        je      .Lj_tail2
        vmovupd (%r8), %ymm1
        vmulpd  (%r11), %ymm3, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r8)
        addq    $32, %r8
        addq    $32, %r11
.Lj_tail2:
        testb   $2, %r10b               /* 2 leftover doubles in the row ?       */
        je      .Lj_tail1
        vmovupd (%r8), %xmm1
        vmulpd  (%r11), %xmm3, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vmovupd %xmm1, (%r8)
        addq    $16, %r8
        addq    $16, %r11
.Lj_tail1:
        testb   $1, %r10b               /* 1 leftover double in the row ?        */
        je      .Lj_finish
        vmovsd  (%r8), %xmm1
        vmulsd  (%r11), %xmm3, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8
        addq    $8, %r11
.Lj_finish:
        /* rcx + 8*n*j processed per row: after the vector loop and the tails
         * %r8 already points at the first element of row i+1 == &B[i+1][0].
         * (An additional addq %r13,%r8 here would skip rows and eventually
         * run past the end of B; that was the bug in the first version.)     */
        addq    $8, %r9                 /* cptr -> A[k][i+1]                     */
        cmpq    %r15, %r8               /* row k start == end of rows 0..k-1     */
        jne     .Liloop

        addq    %r12, %r14              /* arow -> &A[k+1][0]                    */
        addq    %r13, %r15              /* brow -> &B[k+1][0]                    */
        decq    %rdi
        jnz     .Lkloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
