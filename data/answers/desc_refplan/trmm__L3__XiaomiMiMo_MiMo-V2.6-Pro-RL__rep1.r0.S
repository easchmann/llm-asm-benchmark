/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   B <- alpha * (A^T * B)
 *
 *   A : m x m unit lower triangular, row-major; only entries A[k][i] with k > i
 *       are read (the diagonal is implicitly 1), everything else is ignored.
 *   B : m x n, row-major, read and overwritten in place (A and B never overlap).
 *
 * Result row i:  B[i][*] <- alpha * ( B[i][*] + sum_{k=i+1..m-1} A[k][i] * B[k][*] )
 * Rows are processed top-down: when row i is built, every row k > i still holds its
 * original data, so the update can be done in place.
 *
 * Registers
 *   rdi = m, rsi = n (kept for the whole call)
 *   rdx = &A[i+1][i] for the current i   (advance 8*(m+1) per i)
 *   r8  = &B[i][0]
 *   r9  = i        r10 = &B[k][0]        r11 = k
 *   rax = &A[k][i] (advance 8*m per k)
 *   rbx = column j (callee-saved, saved/restored)
 *   r12 = n & -4 : vectorised column bound (callee-saved, saved/restored)
 *   ymm0 = alpha in all four lanes (xmm0.low stays alpha for the scalar parts)
 *
 * Uses only SSE2 / AVX; all loads and stores are unaligned-safe.
 */

        .text
        .globl  trmm
        .type   trmm, @function

trmm:
        pushq   %rbx
        pushq   %r12

        /* r12 = n & -4 : number of columns done by the 4-wide vector loops */
        movq    %rsi, %r12
        andq    $-4, %r12

        /* ymm0 = (alpha, alpha, alpha, alpha);  xmm0.lane0 remains alpha */
        vmovddup       %xmm0, %xmm0
        vinsertf128    $1, %xmm0, %ymm0, %ymm0

        /* rdx = &A[1][0] = A + 8*m   (A walking pointer for the current row i) */
        leaq    (%rdx,%rdi,8), %rdx
        /* r8  = &B[0][0] */
        movq    %rcx, %r8

        xorq    %r9, %r9                        /* i = 0 */

/*--------------------------------------------------------------------*
 * outer loop over the rows of the result
 *--------------------------------------------------------------------*/
.Lrow_i:
        cmpq    %rdi, %r9
        jge     .Ldone

        /* inner loop over k = i+1 .. m-1 */
        leaq    1(%r9), %r11                    /* k = i+1          */
        leaq    (%r8,%rsi,8), %r10              /* r10 = &B[i+1][0] */
        movq    %rdx, %rax                      /* rax = &A[i+1][i] */

.Lrow_k:
        cmpq    %rdi, %r11
        jge     .Lscale

        /* a = A[k][i], broadcast over all four lanes */
        vmovddup    (%rax), %xmm2               /* unaligned-safe 64-bit load */
        vinsertf128 $1, %xmm2, %ymm2, %ymm2     /* ymm2 = (a,a,a,a) */

        /* ---- vector part:  B[i][j] += a * B[k][j], j = 0,4,... < r12 ---- */
        xorq    %rbx, %rbx
        testq   %r12, %r12
        jz      .Lk_scalar
.Lk_vec:
        vmovupd (%r8,%rbx,8),   %ymm3
        vmovupd (%r10,%rbx,8),  %ymm4
        vmulpd  %ymm2, %ymm4,   %ymm4
        vaddpd  %ymm3, %ymm4,   %ymm3
        vmovupd %ymm3,          (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jb      .Lk_vec

        /* ---- scalar tail: j = r12 .. n-1 ---- */
.Lk_scalar:
        cmpq    %rsi, %rbx
        jge     .Lk_next
.Lk_scal:
        movsd   (%r8,%rbx,8),   %xmm3
        movsd   (%r10,%rbx,8),  %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm4
        movsd   %xmm4,          (%r8,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jb      .Lk_scal

.Lk_next:
        leaq    (%rax,%rdi,8),  %rax            /* A[k+1][i] : +8*m */
        leaq    (%r10,%rsi,8),  %r10            /* B row k+1 : +8*n */
        incq    %r11
        jmp     .Lrow_k

/*--------------------------------------------------------------------*
 * scale the finished row i of B by alpha
 *--------------------------------------------------------------------*/
.Lscale:
        xorq    %rbx, %rbx
        testq   %r12, %r12
        jz      .Ls_scalar
.Ls_vec:
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3,        (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jb      .Ls_vec

.Ls_scalar:
        cmpq    %rsi, %rbx
        jge     .Lnext_i
.Ls_scal:
        movsd   (%r8,%rbx,8), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3,        (%r8,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jb      .Ls_scal

        /* ---- advance to row i+1 ---- */
.Lnext_i:
        leaq    8(%rdx,%rdi,8), %rdx            /* &A[i+2][i+1] : +8*(m+1) */
        leaq    (%r8,%rsi,8),   %r8             /* &B[i+1][0]   : +8*n     */
        incq    %r9
        jmp     .Lrow_i

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section        .note.GNU-stack,"",@progbits
