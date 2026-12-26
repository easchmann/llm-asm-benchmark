/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorisation of an n x n symmetric matrix A stored
 * row-major (element (i,j) is A[i*n + j]).  Only the lower triangle
 * (diagonal included) is read; those entries are overwritten by the lower
 * triangular factor L with a positive diagonal, so that A = L * L^T.
 * Entries above the diagonal are left untouched.
 *
 * Return value: 0 on success.  Otherwise k+1, where k is the smallest index
 * whose leading (k+1) x (k+1) block is not positive definite.  In that case
 * A may be partly overwritten.
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 * Uses AVX (256-bit) for the inner products; no AVX-512, no calls.
 *
 * Register allocation:
 *   r12 = n                    rbx = j (current column)
 *   r13 = &A[j*n]              r14 = &A[i*n] (row loop)
 *   r15 = 8*n (row stride)     rcx = rows remaining below j
 *   rdx = p (inner loop)       r10 = number of 8-wide vector blocks
 *   xmm0/ymm0, ymm1 = vector accumulators   xmm6 = scalar tail accumulator
 *   xmm7 = L[j][j]             xmm2/xmm3 = scratch
 */

        .text
        .p2align 4
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n                  */
        cmpq    $1, %rdi
        jl      .Lret0                  /* n < 1: nothing to do     */

        movq    %rsi, %r13              /* r13 = &A[j*n], j = 0     */
        movq    %rdi, %r15
        shlq    $3, %r15                /* r15 = row stride = 8*n   */
        xorq    %rbx, %rbx              /* rbx = j                  */

.Ljloop:
        /* -------- s = sum_{p<j} L[j][p] * L[j][p] -------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm6, %xmm6, %xmm6
        xorq    %rdx, %rdx              /* p = 0                    */
        movq    %rbx, %r10
        shrq    $3, %r10                /* j / 8 blocks of 8        */
        jz      .Ldiag_tail
.Ldiag_v8:
        vmovupd (%r13,%rdx,8), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r13,%rdx,8), %ymm3
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rdx
        decq    %r10
        jnz     .Ldiag_v8
.Ldiag_tail:
        cmpq    %rbx, %rdx
        jge     .Ldiag_sum
        vmovsd  (%r13,%rdx,8), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        incq    %rdx
        jmp     .Ldiag_tail
.Ldiag_sum:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0     /* xmm0 = s                 */

        vmovsd  (%r13,%rbx,8), %xmm2    /* d = A[j][j]              */
        vsubsd  %xmm0, %xmm2, %xmm2     /* d -= s                   */
        vxorpd  %xmm3, %xmm3, %xmm3     /* 0.0                      */
        vucomisd %xmm3, %xmm2           /* compare d ? 0.0          */
        jbe     .Lfail                  /* d <= 0 or d is NaN       */
        vsqrtsd %xmm2, %xmm2, %xmm2     /* ljj = sqrt(d)            */
        vmovsd  %xmm2, (%r13,%rbx,8)    /* A[j][j] = ljj            */
        vmovapd %xmm2, %xmm7            /* keep ljj for the column  */

        /* -------- rows i = j+1 .. n-1 of column j -------- */
        movq    %r12, %rcx
        subq    %rbx, %rcx
        decq    %rcx                    /* rcx = n - j - 1 rows     */
        jle     .Lnextj
        leaq    (%r13,%r15), %r14       /* r14 = &A[(j+1)*n]        */

.Lrowloop:
        /* s = sum_{p<j} L[i][p] * L[j][p] */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm6, %xmm6, %xmm6
        xorq    %rdx, %rdx
        movq    %rbx, %r10
        shrq    $3, %r10
        jz      .Lrow_tail
.Lrow_v8:
        vmovupd (%r13,%rdx,8), %ymm2
        vmovupd (%r14,%rdx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r13,%rdx,8), %ymm2
        vmovupd 32(%r14,%rdx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $8, %rdx
        decq    %r10
        jnz     .Lrow_v8
.Lrow_tail:
        cmpq    %rbx, %rdx
        jge     .Lrow_sum
        vmovsd  (%r13,%rdx,8), %xmm2
        vmovsd  (%r14,%rdx,8), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        incq    %rdx
        jmp     .Lrow_tail
.Lrow_sum:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0     /* xmm0 = s                 */

        vmovsd  (%r14,%rbx,8), %xmm2    /* t = A[i][j] (original)   */
        vsubsd  %xmm0, %xmm2, %xmm2     /* t -= s                   */
        vdivsd  %xmm7, %xmm2, %xmm2     /* t /= L[j][j]             */
        vmovsd  %xmm2, (%r14,%rbx,8)    /* A[i][j] = L[i][j]        */

        addq    %r15, %r14              /* next row                 */
        decq    %rcx
        jnz     .Lrowloop

.Lnextj:
        addq    %r15, %r13              /* rowj -> row j+1          */
        incq    %rbx                    /* j++                      */
        cmpq    %r12, %rbx
        jl      .Ljloop

        xorq    %rax, %rax              /* success: return 0        */
        jmp     .Ldone

.Lfail:
        leaq    1(%rbx), %rax           /* return k+1, k = j        */
        jmp     .Ldone

.Lret0:
        xorq    %rax, %rax

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   cholesky, .-cholesky

        .section        .note.GNU-stack,"",@progbits
