/*
 * atax -- y = A^T * (A * x)
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp);
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 *   for each row i:
 *       tmp[i] = sum_j A[i][j] * x[j]
 *       y[j]  += A[i][j] * tmp[i]
 *
 *   y is zeroed first; tmp is scratch.
 *
 * Implementation notes
 * --------------------
 *  * The dot product accumulates strictly left to right (j = 0 .. n-1) with a
 *    plain multiply followed by a plain add (no FMA), so the value stored in
 *    tmp[i] is bit for bit the value of the obvious scalar loop.
 *  * The y update touches every element independently, so it is done with
 *    256-bit AVX2 vectors; a vector `mul` + `add` (never FMA) performs exactly
 *    the same per element arithmetic as the scalar loop.
 *  * All accesses are unaligned (vmovupd / vmovsd), nothing is assumed about
 *    n or m beyond m >= 1, n >= 1, and no assumption about pointer alignment.
 *  * AVX/AVX2 only, no AVX-512, no calls, no callee saved registers used.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        /* ------------------------------------------------------------- */
        /* y[j] = 0.0 for j = 0 .. n-1                                   */
        /* ------------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0             /* all zero 0.0          */
        movq    %r8, %rax                       /* rax = &y[0]           */
        movq    %rsi, %r10
        shrq    $2, %r10                        /* n / 4 vector blocks   */
        testq   %r10, %r10
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %r10
        jnz     .Lzero_vec
.Lzero_tail:
        movq    %rsi, %r10
        andq    $3, %r10                        /* n % 4 leftovers       */
        jz      .Lzero_done
.Lzero_sca:
        vmovsd  %xmm0, (%rax)                   /* store 0.0             */
        addq    $8, %rax
        decq    %r10
        jnz     .Lzero_sca
.Lzero_done:

        /* ------------------------------------------------------------- */
        /* row loop: rdi = rows left, rdx = current row of A,            */
        /*           r9 = current &tmp[i]                               */
        /* ------------------------------------------------------------- */
.Lrow:
        /* ---- tmp[i] = sum_j A[i][j] * x[j]  (in-order scalar walk) --- */
        vpxor   %xmm1, %xmm1, %xmm1             /* acc = 0.0             */
        xorq    %r10, %r10                      /* j = 0                 */
.Ldot:
        vmovsd  (%rdx,%r10,8), %xmm0            /* A[i][j]               */
        vmulsd  (%rcx,%r10,8), %xmm0, %xmm0     /* * x[j]                */
        vaddsd  %xmm0, %xmm1, %xmm1             /* acc = acc + product   */
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Ldot
        vmovsd  %xmm1, (%r9)                    /* tmp[i] = acc          */

        /* ---- y[j] += A[i][j] * tmp[i]   (vectorised) ---------------- */
        vbroadcastsd (%r9), %ymm8               /* b = tmp[i]            */
        xorq    %r10, %r10                      /* j = 0                 */
        movq    %rsi, %r11
        shrq    $2, %r11                        /* n / 4 vector blocks   */
        testq   %r11, %r11
        jz      .Laxpy_tail
.Laxpy_vec:
        vmovupd (%rdx,%r10,8), %ymm0            /* A[i][j .. j+3]        */
        vmulpd  %ymm8, %ymm0, %ymm0             /* * b                   */
        vaddpd  (%r8,%r10,8), %ymm0, %ymm0      /* + y[j .. j+3]         */
        vmovupd %ymm0, (%r8,%r10,8)             /* y[j .. j+3] = ...     */
        addq    $4, %r10
        decq    %r11
        jnz     .Laxpy_vec
.Laxpy_tail:
        movq    %rsi, %r11
        andq    $3, %r11                        /* n % 4 leftovers       */
        jz      .Lrow_next
.Laxpy_sca:
        vmovsd  (%rdx,%r10,8), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  (%r8,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%r10,8)
        incq    %r10
        decq    %r11
        jnz     .Laxpy_sca

.Lrow_next:
        leaq    (%rdx,%rsi,8), %rdx             /* A  -> next row        */
        addq    $8, %r9                         /* tmp -> next element   */
        decq    %rdi                            /* one less row          */
        jnz     .Lrow

        vzeroupper
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
