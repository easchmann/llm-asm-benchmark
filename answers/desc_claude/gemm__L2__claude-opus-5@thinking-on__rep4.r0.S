/* gemm: C = alpha*A*B + beta*C
 *
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   rdi = ni, rsi = nj, rdx = nk,
 *   xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Computation order follows the straightforward reference loop nest:
 *
 *   for (i) {
 *       for (j) C[i][j] *= beta;
 *       for (k) for (j) C[i][j] += (alpha*A[i][k]) * B[k][j];
 *   }
 *
 * No FMA is used so that rounding matches the scalar reference.
 */

        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd %xmm0, %ymm15       /* alpha in all lanes */
        vbroadcastsd %xmm1, %ymm14       /* beta  in all lanes */

        movq    %rdi, %r10               /* i counter  = ni            */
        movq    %rsi, %r11
        shlq    $3, %r11                 /* r11 = nj*8 (C and B stride) */
        movq    %rdx, %rbx
        shlq    $3, %rbx                 /* rbx = nk*8 (A stride)       */

        movq    %rcx, %r12               /* r12 = C row pointer         */
        movq    %r8,  %r13               /* r13 = A row pointer         */

        .p2align 4
.Li_loop:
/* ---------------- pass 1: C[i][*] *= beta ---------------- */
        movq    %rsi, %rax               /* j count */
        movq    %r12, %r14               /* C ptr   */

        .p2align 4
.Lbeta16:
        cmpq    $16, %rax
        jl      .Lbeta4
        vmulpd  (%r14),    %ymm14, %ymm0
        vmulpd  32(%r14),  %ymm14, %ymm1
        vmulpd  64(%r14),  %ymm14, %ymm2
        vmulpd  96(%r14),  %ymm14, %ymm3
        vmovupd %ymm0, (%r14)
        vmovupd %ymm1, 32(%r14)
        vmovupd %ymm2, 64(%r14)
        vmovupd %ymm3, 96(%r14)
        addq    $128, %r14
        subq    $16, %rax
        jmp     .Lbeta16

        .p2align 4
.Lbeta4:
        cmpq    $4, %rax
        jl      .Lbeta1
        vmulpd  (%r14), %ymm14, %ymm0
        vmovupd %ymm0, (%r14)
        addq    $32, %r14
        subq    $4, %rax
        jmp     .Lbeta4

.Lbeta1:
        testq   %rax, %rax
        jz      .Lbeta_done
        .p2align 4
.Lbeta1_loop:
        vmulsd  (%r14), %xmm14, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    $8, %r14
        decq    %rax
        jnz     .Lbeta1_loop
.Lbeta_done:

/* ---------------- pass 2: rank-1 updates over k ---------------- */
        movq    %rdx, %r15               /* k counter = nk        */
        testq   %r15, %r15
        jle     .Lk_done
        movq    %r9,  %rbp               /* B row pointer = B     */
        movq    %r13, %rcx               /* &A[i][0]              */

        .p2align 4
.Lk_loop:
        vbroadcastsd (%rcx), %ymm13
        vmulpd  %ymm15, %ymm13, %ymm13   /* t = alpha * A[i][k]   */

        movq    %rsi, %rax               /* j count               */
        movq    %r12, %r14               /* C ptr                 */
        movq    %rbp, %r8                /* B ptr                 */

        .p2align 4
.Lj16:
        cmpq    $16, %rax
        jl      .Lj4
        vmovupd (%r8),    %ymm0
        vmovupd 32(%r8),  %ymm1
        vmovupd 64(%r8),  %ymm2
        vmovupd 96(%r8),  %ymm3
        vmulpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm1, %ymm1
        vmulpd  %ymm13, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm3, %ymm3
        vaddpd  (%r14),   %ymm0, %ymm0
        vaddpd  32(%r14), %ymm1, %ymm1
        vaddpd  64(%r14), %ymm2, %ymm2
        vaddpd  96(%r14), %ymm3, %ymm3
        vmovupd %ymm0, (%r14)
        vmovupd %ymm1, 32(%r14)
        vmovupd %ymm2, 64(%r14)
        vmovupd %ymm3, 96(%r14)
        addq    $128, %r8
        addq    $128, %r14
        subq    $16, %rax
        jmp     .Lj16

        .p2align 4
.Lj4:
        cmpq    $4, %rax
        jl      .Lj1
        vmovupd (%r8), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vaddpd  (%r14), %ymm0, %ymm0
        vmovupd %ymm0, (%r14)
        addq    $32, %r8
        addq    $32, %r14
        subq    $4, %rax
        jmp     .Lj4

.Lj1:
        testq   %rax, %rax
        jz      .Lj_done
        .p2align 4
.Lj1_loop:
        vmovsd  (%r8), %xmm0
        vmulsd  %xmm13, %xmm0, %xmm0
        vaddsd  (%r14), %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    $8, %r8
        addq    $8, %r14
        decq    %rax
        jnz     .Lj1_loop
.Lj_done:

        addq    $8, %rcx                 /* next A element in row */
        addq    %r11, %rbp               /* next B row            */
        decq    %r15
        jnz     .Lk_loop
.Lk_done:

        addq    %r11, %r12               /* next C row            */
        addq    %rbx, %r13               /* next A row            */
        decq    %r10
        jnz     .Li_loop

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
