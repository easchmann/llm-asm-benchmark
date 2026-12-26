/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * A^T * B
 *
 * A : m x m, row-major, unit lower triangular.  Only the strictly lower
 *     entries A(k,i), k > i, are read; the diagonal is implicitly 1 and
 *     all other entries are ignored.
 * B : m x n, row-major, overwritten in place with the result.
 *
 * Since A^T is unit upper triangular,
 *     row i of the result  =  alpha * ( B(i,:) + sum_{k>i} A(k,i) * B(k,:) ).
 *
 * Rows are processed in increasing order i = 0..m-1: when row i is
 * computed, rows k > i still hold their original values, and rows < i
 * are already final and are never read again, so the update is safe in
 * place.  For each row i the loop over k is the outer loop (walking a
 * column of A and rows of B downward) and the n contiguous columns are
 * the inner, 4-wide AVX-vectorized loop; afterwards the finished row is
 * scaled by alpha.
 *
 * GNU assembler (AT&T syntax), System V AMD64 ABI, leaf function.
 * Only SSE2/AVX instructions (VEX-encoded), no FMA3 requirement,
 * no AVX-512, no calls.
 */
        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        endbr64
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        subq    $16, %rsp               /* 16-byte aligned slot for alpha */

        movq    %rsi, %r14              /* r14 = n */
        movq    %rdx, %rbp              /* rbp = A base -> &A[i][i]  */
        movq    %rcx, %rbx              /* rbx = B base -> &B[i][0]  */
        vmovsd  %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm15     /* ymm15 = {alpha, alpha, alpha, alpha} */

        movq    %r14, %rsi
        shrq    $2, %rsi                /* rsi = nv  = n >> 2 (4-wide chunks) */
        movq    %r14, %r11
        andq    $3, %r11                /* r11 = rem = n & 3  (scalar tail)   */
        movq    %rdi, %r12              /* r12 = rows left, incl. current row */

        .p2align 4
.Lrow:
        /* ---- B[i][:] += A[k][i] * B[k][:]   for k = i+1 .. m-1 ---- */
        movq    %r12, %rdx
        decq    %rdx                    /* rdx = number of rows below row i */
        je      .Lscale_step
        leaq    (%rbx,%r14,8), %r13     /* r13 = &B[i+1][0] */
        leaq    (%rbp,%rdi,8), %r10     /* r10 = &A[i+1][i] */
        .p2align 4
.Lk_loop:
        vbroadcastsd (%r10), %ymm1      /* ymm1 = {c,c,c,c}, c = A[k][i] */
        movq    %rbx, %r8               /* r8 = &B[i][0]  (destination row) */
        movq    %r13, %r9               /* r9 = &B[k][0]  (source row)      */
        movq    %rsi, %rcx
        testb   $1, %cl                 /* odd chunk count: one chunk alone */
        je      .Laxpy_even
        vmulpd  (%r9), %ymm1, %ymm2
        vaddpd  (%r8), %ymm2, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %r9
.Laxpy_even:
        shrq    $1, %rcx                /* rcx = pairs of 4-double chunks */
        je      .Laxpy_tail_check
        .p2align 4
.Laxpy_pair:
        vmulpd  (%r9), %ymm1, %ymm2     /* c * B[k][j .. j+3]   */
        vmulpd  32(%r9), %ymm1, %ymm3   /* c * B[k][j+4 .. j+7] */
        vaddpd  (%r8), %ymm2, %ymm0     /* += B[i][j .. j+3]    */
        vaddpd  32(%r8), %ymm3, %ymm4   /* += B[i][j+4 .. j+7]  */
        vmovupd %ymm0, (%r8)
        vmovupd %ymm4, 32(%r8)
        addq    $64, %r8
        addq    $64, %r9
        decq    %rcx
        jne     .Laxpy_pair
.Laxpy_tail_check:
        testq   %r11, %r11
        je      .Lk_next
        movq    %r11, %rcx
.Laxpy_tail:
        vmovsd  (%r9), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2     /* A(k,i) * B[k][j] */
        vaddsd  (%r8), %xmm2, %xmm0     /* += B[i][j]       */
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rcx
        jne     .Laxpy_tail
.Lk_next:
        leaq    (%r13,%r14,8), %r13     /* next row k of B            */
        leaq    (%r10,%rdi,8), %r10     /* A[k][i] down one row (stride m) */
        decq    %rdx
        jne     .Lk_loop

        /* ---- B[i][:] *= alpha ---- */
.Lscale_step:
        movq    %rbx, %r8
        movq    %rsi, %rcx
        testb   $1, %cl
        je      .Lscale_even
        vmulpd  (%r8), %ymm15, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
.Lscale_even:
        shrq    $1, %rcx
        je      .Lscale_tail_check
        .p2align 4
.Lscale_pair:
        vmulpd  (%r8), %ymm15, %ymm0
        vmulpd  32(%r8), %ymm15, %ymm2
        vmovupd %ymm0, (%r8)
        vmovupd %ymm2, 32(%r8)
        addq    $64, %r8
        decq    %rcx
        jne     .Lscale_pair
.Lscale_tail_check:
        testq   %r11, %r11
        je      .Lrow_next
        movq    %r11, %rcx
.Lscale_tail:
        vmulsd  (%r8), %xmm15, %xmm0    /* alpha * B[i][j] */
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        decq    %rcx
        jne     .Lscale_tail

.Lrow_next:
        leaq    (%rbx,%r14,8), %rbx     /* rbx = &B[i+1][0]   */
        leaq    8(,%rdi,8), %rax        /* rax = (m+1) * 8    */
        addq    %rax, %rbp              /* rbp = &A[i+1][i+1] */
        decq    %r12
        jne     .Lrow

        vzeroupper
        addq    $16, %rsp
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
