/* =================================================================
 * long cholesky(long n, double *A);
 *
 * A is an n x n matrix in row major order:  element (i,j) is
 * A[i*n + j].  Only the lower triangle (j <= i) is read from; the
 * entries strictly above the diagonal are never touched and keep
 * their input values.
 *
 * On success the lower triangle of A (diagonal included) is replaced
 * by the Cholesky factor L of the lower triangle of A, i.e. the
 * unique lower triangular L with positive diagonal s.t.
 * A_orig = L * L^T, and the function returns 0.
 *
 * If A is not positive definite the function returns k+1 for the
 * smallest k whose leading (k+1) x (k+1) principal submatrix fails to
 * be positive definite (A may then be partly overwritten).
 *
 * Calling convention: System V AMD64,  n in %rdi,  A in %rsi.
 * No function calls, no heap use.  Registers %rbx, %r12..%r15 are
 * saved and restored.
 *
 * Algorithm (left looking), for k = 0..n-1
 *     d = A[k][k] - sum_{j<k} A[k][j]^2
 *     fail (return k+1) if not (d > 0)     (catches NaN as well)
 *     A[k][k] = sqrt(d)
 *     for i = k+1..n-1
 *         A[i][k] = ( A[i][k] - sum_{j<k} A[i][j]*A[k][j] ) / A[k][k]
 *
 * All rows are contiguous, so the inner sums are dot products of two
 * contiguous arrays of length k; they are evaluated with 32-bit ...
 * i.e. 256-bit AVX vectors (4 doubles), with 4 accumulators and
 * three levels of unrolling, followed by a scalar tail of at most
 * three elements.  Only AVX/SSE2 instructions are used (no FMA, no
 * AVX-512), and all loads are unaligned (so any alignment of A works).
 * ================================================================= */

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = n (kept)             */
        leaq    (,%rdi,8), %r12         /* r12 = 8*n = row stride     */
        testq   %rdi, %rdi
        jle     .Lret_zero              /* nothing to do for n <= 0   */

        movq    %rsi, %r13              /* r13 = &A[k][0]  (row k)    */
        movq    %rsi, %r14              /* r14 = &A[k][k]  (diagonal) */
        xorl    %r15d, %r15d            /* r15 = k                    */

        .p2align 4
.Lk_loop:
        cmpq    %rbx, %r15
        jae     .Lret_zero              /* all columns done -> 0      */

        /* ---------------- diagonal pivot --------------------------
         * d = A[k][k] - sum_{j<k} A[k][j]*A[k][j]
         * accumulated strictly left to right (matches plain C order).
         */
        vmovsd  (%r14), %xmm8           /* d = A[k][k]                */
        movq    %r13, %rax              /* rax over A[k][0..k-1]      */
        .p2align 4
.Ldiag_sum:
        cmpq    %r14, %rax
        jae     .Ldiag_done             /* through A[k][k-1]          */
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm8, %xmm8     /* d -= A[k][j]^2             */
        addq    $8, %rax
        jmp     .Ldiag_sum
.Ldiag_done:

        vxorpd  %xmm9, %xmm9, %xmm9     /* 0.0                        */
        vucomisd %xmm9, %xmm8           /* flags for (d ? 0.0)        */
        jbe     .Lnot_pd                /* d <= 0 or NaN -> fail      */

        vsqrtsd %xmm8, %xmm8, %xmm8     /* xmm8 = L[k][k]  (kept)     */
        vmovsd  %xmm8, (%r14)           /* A[k][k] = L[k][k]          */

        /* ---------------- column k below the diagonal ----------------
         * A[i][k] = ( A[i][k] - dot(row i, row k) ) / L[k][k]
         * for i = k+1 .. n-1;  dot lengths are k elements each.
         */
        movq    %rbx, %rcx
        subq    %r15, %rcx
        decq    %rcx                    /* rcx = n-k-1 rows to do     */
        jz      .Lk_next

        leaq    (%r14,%r12), %r10       /* r10 = &A[i][k]             */
        movq    %r14, %r11
        subq    %r13, %r11              /* r11 = 8*k  (dot length)    */

        .p2align 4
.Li_loop:
        vpxor   %ymm0, %ymm0, %ymm0     /* 4 accumulators             */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm5, %ymm5, %ymm5     /* scalar tail accumulator    */

        movq    %r10, %rax
        subq    %r11, %rax              /* rax = &A[i][0]             */
        movq    %r13, %rdx              /* rdx = &A[k][0]             */
        movq    %r15, %rdi
        shrq    $2, %rdi               /* rdi = k>>2  4-wide chunks   */
        jz      .Li_vec2

        .p2align 4
.Li_vec4_loop:                          /* 16 doubles per iteration   */
        cmpq    $4, %rdi
        jb      .Li_vec2
        vmovupd (%rax), %ymm4
        vmovupd 32(%rax), %ymm6
        vmovupd 64(%rax), %ymm7
        vmovupd 96(%rax), %ymm9
        vmulpd  (%rdx), %ymm4, %ymm4
        vmulpd  32(%rdx), %ymm6, %ymm6
        vmulpd  64(%rdx), %ymm7, %ymm7
        vmulpd  96(%rdx), %ymm9, %ymm9
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm3, %ymm3
        addq    $128, %rax
        addq    $128, %rdx
        subq    $4, %rdi
        jmp     .Li_vec4_loop

        .p2align 4
.Li_vec2:                               /* 8 doubles per iteration    */
        cmpq    $2, %rdi
        jb      .Li_vec1
        vmovupd (%rax), %ymm4
        vmovupd 32(%rax), %ymm6
        vmulpd  (%rdx), %ymm4, %ymm4
        vmulpd  32(%rdx), %ymm6, %ymm6
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        addq    $64, %rax
        addq    $64, %rdx
        subq    $2, %rdi
        jmp     .Li_vec2

.Li_vec1:                               /* 4 doubles                  */
        testq   %rdi, %rdi
        jz      .Li_tail
        vmovupd (%rax), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rdx

        .p2align 4
.Li_tail:                               /* at most 3 doubles left     */
        cmpq    %r10, %rax
        jae     .Li_reduce
        vmovsd  (%rax), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        addq    $8, %rax
        addq    $8, %rdx
        jmp     .Li_tail

.Li_reduce:                             /* complete the dot product   */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* two halves -> one pair     */
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1[0] = xmm0[1]          */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0     /* xmm0 = sum_{j<k} ...       */

        vmovsd  (%r10), %xmm4           /* s = A[i][k]                */
        vsubsd  %xmm0, %xmm4, %xmm4     /* s -= dot                   */
        vdivsd  %xmm8, %xmm4, %xmm4     /* s / L[k][k]                */
        vmovsd  %xmm4, (%r10)           /* A[i][k] = L[i][k]          */

        addq    %r12, %r10              /* next row: &A[i+1][k]       */
        decq    %rcx
        jnz     .Li_loop

        /* ---------------- next column ---------------- */
.Lk_next:
        incq    %r15                    /* k++                        */
        addq    %r12, %r13              /* &A[k][0]                   */
        addq    %r12, %r14
        addq    $8, %r14                /* &A[k+1][k+1]               */
        jmp     .Lk_loop

        /* ---------------- failure: return k+1 ---------------- */
.Lnot_pd:
        movl    %r15d, %eax
        addl    $1, %eax
        jmp     .Lret

        /* ---------------- success: return 0 ---------------- */
.Lret_zero:
        xorl    %eax, %eax

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
