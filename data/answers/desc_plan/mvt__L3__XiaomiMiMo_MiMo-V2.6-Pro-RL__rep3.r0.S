/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Algorithm: one sweep over the rows of the row-major matrix A.  For row i,
 * one loop over j = 0 .. n-1 fuses
 *      d     += A[i][j] * y_1[j]      (row dot product, later added to x1[i])
 *      x2[j] += A[i][j] * y_2[i]      (A^T * y_2 column update)
 * so every element of A is loaded exactly once and only contiguous memory is
 * touched.  The inner loop is vectorised in chunks of 4 doubles (AVX/AVX2),
 * the final 0..3 elements of a row use scalar SSE2-in-VEX operations.
 *
 * Registers:
 *   rdi = n (immutable)          rsi  = &x1[i], +8 per row
 *   rdx = x2 (base, immutable)   rcx  = y_1 (base, immutable)
 *   r8  = &y_2[i], +8 per row    r9   = &A[i*n], + 8*n per row
 *   rax = V = n & ~3             r10  = rows remaining
 *   r11 = j (element index, used with scale 8 -> byte offset 8*j)
 *   ymm0 = 4 lane dot accumulators, xmm6 = tail dot accumulator
 *   ymm1 = A chunk / temp, ymm2 = y_1 chunk, ymm3 = broadcast of y_2[i],
 *   ymm4 = temporary
 *
 * No callee-saved register is used; the stack is untouched; no call is made.
 */

        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        movq    %rdi, %rax
        andq    $-4, %rax               /* V = n & ~3  (multiple of 4)      */
        movq    %rdi, %r10              /* rows remaining                   */

        .p2align 4
.Lrow:
        /* ----- start of row i ----------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* dot lanes p0..p3 = 0             */
        vxorpd  %xmm6, %xmm6, %xmm6     /* tail dot accumulator = 0         */
        vbroadcastsd (%r8), %ymm3       /* ymm3 = [y_2[i], y_2[i], ...]     */
        xorl    %r11d, %r11d            /* j = 0                            */

        testq   %rax, %rax
        jz      .Ltail                  /* V == 0  ->  only scalar tail     */

        .p2align 4
.Lvec:                                  /* j = 0,4,8,... < V                */
        vmovupd (%r9,%r11,8), %ymm1     /* A[i][j..j+3]                     */
        vmovupd (%rcx,%r11,8), %ymm2    /* y_1[j..j+3]                      */
        vmulpd  %ymm2, %ymm1, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0     /* dot lanes += A * y_1             */
        vmulpd  %ymm3, %ymm1, %ymm4
        vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%r11,8)    /* x2[j..j+3] += A * y_2[i]         */
        addq    $4, %r11                /* j += 4                           */
        cmpq    %rax, %r11
        jb      .Lvec

.Ltail:                                 /* j = V .. n-1  (0..3 elements)    */
        cmpq    %rdi, %r11
        jae     .Lreduce

        .p2align 4
.Ltloop:
        vmovsd  (%r9,%r11,8), %xmm1     /* a = A[i][j]                      */
        vmovsd  (%rcx,%r11,8), %xmm2    /* y_1[j]                           */
        vmulsd  %xmm2, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6     /* tail dot += a * y_1[j]           */

        vmulsd  (%r8), %xmm1, %xmm1     /* a * y_2[i]                       */
        vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%r11,8)    /* x2[j] += a * y_2[i]              */

        incq    %r11
        cmpq    %rdi, %r11
        jb      .Ltloop

.Lreduce:                               /* horizontal sum -> x1[i]          */
        vextractf128 $1, %ymm0, %xmm1   /* [p2,p3]                          */
        vaddpd  %xmm0, %xmm1, %xmm1     /* [p0+p2, p1+p3]                   */
        vunpckhpd %xmm1, %xmm1, %xmm2   /* p1+p3                            */
        vaddsd  %xmm2, %xmm1, %xmm1     /* p0+p1+p2+p3                      */
        vaddsd  %xmm6, %xmm1, %xmm1     /* + tail elements                  */

        vaddsd  (%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)           /* x1[i] += row dot product         */

        /* ----- advance to the next row -------------------------------- */
        addq    $8, %rsi                /* &x1[i+1]                         */
        addq    $8, %r8                 /* &y_2[i+1]                        */
        leaq    (%r9,%rdi,8), %r9       /* &A[i*n] + 8*n = &A[(i+1)*n]      */
        decq    %r10
        jnz     .Lrow

        vzeroupper
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
