/*
 *  trmm:  B := alpha * A^T * B
 *
 *   A : m x m, row-major, unit lower triangular.  Only the strictly lower
 *       entries A[k][i] with k > i are used; the diagonal is treated as 1.
 *       Every other entry of A is ignored.
 *   B : m x n, row-major, overwritten in place.
 *
 *   result[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 *   Rows i are processed in increasing order.  Row i only reads rows k >= i
 *   of B and only writes row i, and rows k > i are still untouched at that
 *   point, so the in-place update is safe.
 *
 *   System V AMD64:  rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
 *
 *   No external calls, no AVX-512.
 *
 *   NOTE on alpha: xmm0 is used as an accumulator in the AVX loops, so alpha
 *   is stored to a stack slot at entry, broadcast into ymm15 for the vector
 *   loops and reloaded into xmm7 (after the vector code, which clobbers
 *   ymm0..ymm8) for the scalar tail loop.
 */

        .text
        .globl  trmm
        .type   trmm, @function

trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               /* 0(%rsp) holds alpha                */

        movq    %rdi, %r12              /* m                                  */
        movq    %rsi, %r13              /* n                                  */
        movq    %rdx, %rbx              /* A                                  */
        movq    %rcx, %rbp              /* B                                  */

        movq    %r12, %r14
        shlq    $3, %r14                /* r14 = 8*m  (A row stride)          */
        movq    %r13, %r15
        shlq    $3, %r15                /* r15 = 8*n  (B row stride)          */

        vmovsd  %xmm0, 0(%rsp)          /* save alpha (not kept in xmm0!)     */
        vbroadcastsd 0(%rsp), %ymm15    /* ymm15 = [a a a a]                  */

        movq    %rbp, %r8               /* cursor: first column still to do   */

        /* ----------------------------------------------------------------
         *  16 columns at a time
         * ---------------------------------------------------------------- */
        movq    %r13, %rsi
        shrq    $4, %rsi                /* n / 16                             */
        je      .Lno16

.L16blk:
        movq    %r12, %r11              /* rows left to process (m - i)       */
        movq    %r8, %r9                /* ptr to B[i][j]                     */
        leaq    (%rbx,%r14), %r10       /* ptr to A[i+1][i],  i = 0           */
        leaq    8(%r14), %rcx           /* step A[i+1][i] -> A[i+2][i+1]      */

.L16row:
        vmovupd 0(%r9), %ymm0
        vmovupd 32(%r9), %ymm1
        vmovupd 64(%r9), %ymm2
        vmovupd 96(%r9), %ymm3

        leaq    -1(%r11), %rax          /* number of terms k = i+1 .. m-1     */
        testq   %rax, %rax
        jle     .L16store
        leaq    (%r9,%r15), %rdx        /* ptr to B[k][j]  (k = i+1)          */
        movq    %r10, %rdi              /* ptr to A[k][i]  (k = i+1)          */

.L16k:
        vbroadcastsd (%rdi), %ymm4      /* a = A[k][i]                        */
        vmovupd 0(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd 64(%rdx), %ymm7
        vmulpd  %ymm7, %ymm4, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmovupd 96(%rdx), %ymm8
        vmulpd  %ymm8, %ymm4, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3

        addq    %r15, %rdx              /* next row of B                      */
        addq    %r14, %rdi              /* next row of A                      */
        decq    %rax
        jnz     .L16k

.L16store:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 0(%r9)
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, 32(%r9)
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm2, 64(%r9)
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm3, 96(%r9)

        addq    %r15, %r9               /* next row of B                      */
        addq    %rcx, %r10              /* next i of A                        */
        decq    %r11
        jnz     .L16row

        addq    $128, %r8               /* 16 columns further                 */
        decq    %rsi
        jnz     .L16blk

.Lno16:
        /* ----------------------------------------------------------------
         *  8 columns if leftover
         * ---------------------------------------------------------------- */
        movq    %r13, %rsi
        andq    $8, %rsi
        je      .Lno8

        movq    %r12, %r11
        movq    %r8, %r9
        leaq    (%rbx,%r14), %r10
        leaq    8(%r14), %rcx

.L8row:
        vmovupd 0(%r9), %ymm0
        vmovupd 32(%r9), %ymm1

        leaq    -1(%r11), %rax
        testq   %rax, %rax
        jle     .L8store
        leaq    (%r9,%r15), %rdx
        movq    %r10, %rdi

.L8k:
        vbroadcastsd (%rdi), %ymm4
        vmovupd 0(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        addq    %r15, %rdx
        addq    %r14, %rdi
        decq    %rax
        jnz     .L8k

.L8store:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 0(%r9)
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, 32(%r9)

        addq    %r15, %r9
        addq    %rcx, %r10
        decq    %r11
        jnz     .L8row

        addq    $64, %r8                /* 8 columns further                  */

.Lno8:
        /* ----------------------------------------------------------------
         *  4 columns if leftover
         * ---------------------------------------------------------------- */
        movq    %r13, %rsi
        andq    $4, %rsi
        je      .Lno4

        movq    %r12, %r11
        movq    %r8, %r9
        leaq    (%rbx,%r14), %r10
        leaq    8(%r14), %rcx

.L4row:
        vmovupd 0(%r9), %ymm0

        leaq    -1(%r11), %rax
        testq   %rax, %rax
        jle     .L4store
        leaq    (%r9,%r15), %rdx
        movq    %r10, %rdi

.L4k:
        vbroadcastsd (%rdi), %ymm4
        vmovupd 0(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        addq    %r15, %rdx
        addq    %r14, %rdi
        decq    %rax
        jnz     .L4k

.L4store:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 0(%r9)

        addq    %r15, %r9
        addq    %rcx, %r10
        decq    %r11
        jnz     .L4row

        addq    $32, %r8                /* 4 columns further                  */

.Lno4:
        /* ----------------------------------------------------------------
         *  up to 3 leftover columns: scalar SSE2 loop
         * ---------------------------------------------------------------- */
        movq    %r13, %rsi
        andq    $3, %rsi
        je      .Ldone

        /* alpha was clobbered in xmm0 by the AVX accumulators: reload it   */
        movsd   0(%rsp), %xmm7

.Lcol:
        movq    %r8, %rdx               /* ptr to B[i][j]                     */
        movq    %r12, %r11              /* rows left (m - i)                  */
        leaq    (%rbx,%r14), %r10       /* ptr to A[i+1][i]                   */

.Lrow:
        movsd   0(%rdx), %xmm4          /* s = B[i][j]                        */

        leaq    -1(%r11), %rax
        testq   %rax, %rax
        jle     .Lstore
        leaq    (%rdx,%r15), %rdi       /* ptr to B[k][j], k = i+1            */
        movq    %r10, %rcx              /* ptr to A[k][i], k = i+1            */

.Lk:
        movsd   0(%rcx), %xmm5          /* a = A[k][i]                        */
        mulsd   0(%rdi), %xmm5          /* a * B[k][j]                        */
        addsd   %xmm5, %xmm4            /* s += ...                           */
        addq    %r15, %rdi
        addq    %r14, %rcx
        decq    %rax
        jnz     .Lk

.Lstore:
        mulsd   %xmm7, %xmm4            /* * alpha                            */
        movsd   %xmm4, 0(%rdx)          /* B[i][j] = ...                      */

        addq    %r15, %rdx              /* next row of B                      */
        addq    %r14, %r10              /* next i of A: A[i+1][i] + 8*m       */
        addq    $8, %r10                /*         ...      + 8               */
        decq    %r11
        jnz     .Lrow

        addq    $8, %r8                 /* next column                        */
        decq    %rsi
        jnz     .Lcol

.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm
