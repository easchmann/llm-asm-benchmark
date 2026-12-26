/* gemm.S
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * Row-major layout:
 *     A: ni x nk      A[i*nk + k]
 *     B: nk x nj      B[k*nj + j]
 *     C: ni x nj      C[i*nj + j]
 *
 * Both loops of the reference implementation are implemented in the
 * very same arithmetic order, so the results are bit-identical to
 *
 *     C[i*nj+j] *= beta;
 *     C[i*nj+j] += (alpha * A[i*nk+k]) * B[k*nj+j];
 *
 * (inner products are accumulated over j with vector registers, no FMA
 *  is used so that every operation is rounded exactly as in the C code).
 *
 * x86-64 System V AMD64 ABI argument registers:
 *     rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B,
 *     xmm0 = alpha, xmm1 = beta
 *
 * Only SSE2/AVX instructions are used (AVX2-optional features are not
 * required), no other function is called, no memory outside the arrays
 * is touched.
 *
 * Register use inside the routine:
 *     rdi  = i loop counter (ni)
 *     rbx  = row stride in bytes = 8*nj
 *     r12  = nj        r13 = nk
 *     r14  = base of the current C row      (&C[i][0])
 *     r15  = base of B                      (&B[0][0])
 *     rax  = base of the current A row      (&A[i][0], advanced by 8 per k)
 *     rbp  = base of the current B row      (&B[k][0], advanced by rbx per k)
 *     rdx  = running C address,  r10 = running B address,  rcx = j counter
 *     r11  = k loop counter
 *     xmm0 = alpha (preserved), xmm1 = beta (preserved)
 *     xmm2 = t = alpha*A[i][k],  ymm3 = broadcast of t
 *     ymm7/xmm7 = broadcast of beta
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r12              /* r12 = nj                       */
        movq    %rdx, %r13              /* r13 = nk                       */
        movq    %rcx, %r14              /* r14 = &C[i][0] (current row)   */
        movq    %r8,  %rax              /* rax = &A[i][0] (current row)   */
        movq    %r9,  %r15              /* r15 = &B[0][0] (base of B)     */
        movq    %rsi, %rbx
        shlq    $3,   %rbx              /* rbx = 8*nj = bytes per row     */

        /* broadcast beta:  xmm7 = [beta,beta], ymm7 = [beta]*4          */
        vmovddup    %xmm1, %xmm7
        vinsertf128 $1,    %xmm7, %ymm7, %ymm7

        testq   %rdi, %rdi
        jz      .Lend

/* ============================ i loop ================================ */
.Li_loop:

        /* -------------------- C[i][j] *= beta ------------------------- */
        movq    %r14, %rdx              /* rdx = C pointer                */
        movq    %r12, %rcx              /* rcx = remaining elements       */
        cmpq    $8,   %rcx
        jb      .Lbeta_t4

.Lbeta_vec:                             /* 8 elements (two ymm) per pass  */
        vmovupd  (%rdx),    %ymm4
        vmovupd  32(%rdx),  %ymm5
        vmulpd   %ymm7, %ymm4, %ymm4
        vmulpd   %ymm7, %ymm5, %ymm5
        vmovupd  %ymm4, (%rdx)
        vmovupd  %ymm5, 32(%rdx)
        addq     $64, %rdx
        subq     $8,  %rcx
        cmpq     $8,  %rcx
        jae      .Lbeta_vec

.Lbeta_t4:
        cmpq     $4,  %rcx
        jb       .Lbeta_t2
        vmovupd  (%rdx), %ymm4
        vmulpd   %ymm7, %ymm4, %ymm4
        vmovupd  %ymm4, (%rdx)
        addq     $32, %rdx
        subq     $4,  %rcx

.Lbeta_t2:
        cmpq     $2,  %rcx
        jb       .Lbeta_t1
        vmovupd  (%rdx), %xmm4           /* xmm7 = [beta,beta]            */
        vmulpd   %xmm7, %xmm4, %xmm4
        vmovupd  %xmm4, (%rdx)
        addq     $16, %rdx
        subq     $2,  %rcx

.Lbeta_t1:
        testq    %rcx, %rcx
        jz       .Lbeta_end
        vmovsd   (%rdx), %xmm4
        vmulsd   %xmm1, %xmm4, %xmm4     /* beta (scalar, kept in xmm1)   */
        vmovsd   %xmm4, (%rdx)
.Lbeta_end:

        /* ------------- C[i][j] += alpha*A[i][k]*B[k][j] --------------- */
        movq     %r15, %rbp              /* rbp = &B[k][0]               */
        movq     %r13, %r11              /* r11 = k counter = nk         */

.Lk_loop:
        /* t = alpha * A[i][k]  (exactly one rounding)                   */
        vmulsd      (%rax), %xmm0, %xmm2            /* xmm2 = t          */
        vmovddup    %xmm2, %xmm3                    /* xmm3 = [t,t]      */
        vinsertf128 $1, %xmm3, %ymm3, %ymm3         /* ymm3 = [t]*4      */

        movq    %r14, %rdx              /* C running pointer             */
        movq    %rbp, %r10              /* B running pointer             */
        movq    %r12, %rcx              /* j counter = nj                */
        cmpq    $8,   %rcx
        jb      .Lacc_t4

.Lacc_vec:                              /* 8 elements (two ymm) per pass */
        vmovupd  (%rdx),     %ymm4
        vmovupd  32(%rdx),   %ymm5
        vmovupd  (%r10),     %ymm6
        vmovupd  32(%r10),   %ymm8
        vmulpd   %ymm3, %ymm6, %ymm6
        vmulpd   %ymm3, %ymm8, %ymm8
        vaddpd   %ymm6, %ymm4, %ymm4
        vaddpd   %ymm8, %ymm5, %ymm5
        vmovupd  %ymm4, (%rdx)
        vmovupd  %ymm5, 32(%rdx)
        addq     $64, %rdx
        addq     $64, %r10
        subq     $8,  %rcx
        cmpq     $8,  %rcx
        jae      .Lacc_vec

.Lacc_t4:
        cmpq     $4,  %rcx
        jb       .Lacc_t2
        vmovupd  (%rdx), %ymm4
        vmovupd  (%r10), %ymm6
        vmulpd   %ymm3, %ymm6, %ymm6
        vaddpd   %ymm6, %ymm4, %ymm4
        vmovupd  %ymm4, (%rdx)
        addq     $32, %rdx
        addq     $32, %r10
        subq     $4,  %rcx

.Lacc_t2:
        cmpq     $2,  %rcx
        jb       .Lacc_t1
        vmovupd  (%rdx), %xmm4
        vmovupd  (%r10), %xmm6
        vmulpd   %xmm3, %xmm6, %xmm6
        vaddpd   %xmm6, %xmm4, %xmm4
        vmovupd  %xmm4, (%rdx)
        addq     $16, %rdx
        addq     $16, %r10
        subq     $2,  %rcx

.Lacc_t1:
        testq    %rcx, %rcx
        jz       .Lacc_end
        vmovsd   (%rdx), %xmm4
        vmulsd   (%r10), %xmm2, %xmm6    /* xmm2 = t = alpha*A[i][k]     */
        vaddsd   %xmm6, %xmm4, %xmm4
        vmovsd   %xmm4, (%rdx)
.Lacc_end:

        addq     $8,  %rax               /* next A[i][k]                 */
        addq     %rbx, %rbp              /* next row of B                */
        decq     %r11
        jnz      .Lk_loop

        /* ------------------- next i ---------------------------------- */
        addq     %rbx, %r14              /* next row of C; rax already    */
        decq     %rdi                    /* points at the next row of A   */
        jnz      .Li_loop

.Lend:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
