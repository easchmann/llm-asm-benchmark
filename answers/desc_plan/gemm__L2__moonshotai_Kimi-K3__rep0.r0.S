/* ==========================================================================
 * gemm.S
 *
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   Computes C = alpha*A*B + beta*C
 *   A: ni x nk, B: nk x nj, C: ni x nj, all row-major, non-overlapping.
 *
 * System V AMD64 argument assignment:
 *   rdi = ni    rsi = nj    rdx = nk
 *   xmm0 = alpha   xmm1 = beta
 *   rcx = C     r8 = A     r9 = B
 *
 * Instruction set: AVX2 (no FMA, no AVX-512).  All VEX-encoded, so there
 * are no SSE<->AVX transition penalties.
 * ========================================================================== */
    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------------
     * Pass 1: C *= beta, as a flat loop over N = ni*nj doubles.
     *   rax = N (element count)
     *   r10 = cursor, r11 = end of the 4-wide vector part
     * ------------------------------------------------------------------ */
    movq    %rdi, %rax
    imulq   %rsi, %rax              /* rax = N = ni*nj (64-bit)      */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = [beta x4]; note this    */
                                    /* also makes xmm1 = [beta,beta]  */
    movq    %rcx, %r10              /* cursor = C                     */
    movq    %rax, %r11
    andq    $-4, %r11               /* N & ~3                         */
    shlq    $3, %r11                /* byte length of vector part     */
    addq    %rcx, %r11              /* r11 = end of vector part       */
    cmpq    %r11, %r10
    jae     .Lp1_tail               /* fewer than 4 elements          */
.Lp1_vloop:
    vmovupd (%r10), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r10)
    addq    $32, %r10
    cmpq    %r11, %r10
    jb      .Lp1_vloop
.Lp1_tail:                          /* N % 4 elements left: 2 + 1     */
    testq   $2, %rax
    jz      .Lp1_t1
    vmovupd (%r10), %xmm3
    vmulpd  %xmm1, %xmm3, %xmm3     /* xmm1 = low half of ymm1 = [beta,beta] */
    vmovupd %xmm3, (%r10)
    addq    $16, %r10
.Lp1_t1:
    testq   $1, %rax
    jz      .Lp1_done
    vmovsd  (%r10), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10)
.Lp1_done:

    /* ------------------------------------------------------------------
     * Pass 2: C += alpha*A*B, loop order i, k, j (vectorize over j).
     *
     *   rbx = nj*8               row stride of B and C in bytes
     *   r14 = (nj & ~3)*8        byte length of the 4-wide part of a row
     *   r13 = A element cursor (walks A linearly)
     *   r11 = C row cursor
     *   rbp = i countdown
     *   r10 = end of current A row  (k-loop bound)
     *   r15 = B row cursor
     *   rax = j byte offset within a row
     * ------------------------------------------------------------------ */
    leaq    (,%rsi,8), %rbx         /* nj*8                           */
    movq    %rsi, %r14
    andq    $-4, %r14
    shlq    $3, %r14                /* (nj & ~3)*8                    */
    movq    %r8, %r13               /* A cursor                       */
    movq    %rcx, %r11              /* C row cursor                   */
    movq    %rdi, %rbp              /* i = ni (>= 1, do-while)        */

.Li_loop:
    leaq    (%r13,%rdx,8), %r10     /* end of current A row           */
    movq    %r9, %r15               /* reset B row cursor             */
.Lk_loop:                           /* nk >= 1: do-while              */
    vmovsd  (%r13), %xmm2           /* A[i][k]                        */
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * A[i][k]                */
    vbroadcastsd %xmm2, %ymm2       /* broadcast to 4 lanes (AVX2)    */
                                    /* (xmm2 is now [a,a] as well)    */
    xorl    %eax, %eax              /* j byte offset = 0              */
    testq   %r14, %r14
    jz      .Lj_tail                /* nj < 4: no vector work         */
.Lj_vloop:                          /* C[i][j..j+3] += a * B[k][j..j+3] */
    vmovupd (%r11,%rax), %ymm4
    vmulpd  (%r15,%rax), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax)
    addq    $32, %rax
    cmpq    %r14, %rax
    jb      .Lj_vloop
.Lj_tail:                           /* nj % 4 elements left: 2 + 1    */
    testq   $2, %rsi
    jz      .Lj_t1
    vmovupd (%r11,%rax), %xmm4
    vmulpd  (%r15,%rax), %xmm2, %xmm3   /* xmm2 = [a,a] (low half of ymm2) */
    vaddpd  %xmm3, %xmm4, %xmm4
    vmovupd %xmm4, (%r11,%rax)
    addq    $16, %rax
.Lj_t1:
    testq   $1, %rsi
    jz      .Lj_done
    vmovsd  (%r11,%rax), %xmm4
    vmulsd  (%r15,%rax), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax)
.Lj_done:
    addq    $8, %r13                /* next A element                 */
    addq    %rbx, %r15              /* next B row                     */
    cmpq    %r10, %r13
    jb      .Lk_loop
    addq    %rbx, %r11              /* next C row                     */
    subq    $1, %rbp
    jnz     .Li_loop

    /* ------------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------------ */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbp
    popq    %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
