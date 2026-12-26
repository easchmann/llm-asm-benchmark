/*
 * gemm.S
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * Row-major, element (i,j) of a matrix with c columns is at i*c + j.
 * For every i:
 *     row_i(C) *= beta;
 *     for k: row_i(C) += alpha*A[i][k] * row_k(B);
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax, no external calls.
 * Uses AVX (VEX) instructions only (no AVX-512, no AVX2-only forms).
 * The per-element operation sequence (IEEE double multiply / add, no
 * FMA contraction) exactly matches the C reference loop, so results
 * are bit-identical to the scalar reference.
 *
 * Register mapping on entry (SysV):
 *   %rdi = ni   %rsi = nj   %rdx = nk
 *   %xmm0 = alpha   %xmm1 = beta
 *   %rcx = C    %r8 = A     %r9 = B
 *
 * Internal usage:
 *   %rdi  rows remaining            %r13 = nj
 *   %rbx  current row of C          %r14 = nj*8  (C/B row stride)
 *   %r12  current row of A          %r15 = one-past-end of B
 *   %rbp  nk*8 (A row stride)       %r11 = running pointer in A row
 *   %r10  running pointer in C row  %rax  running pointer in B
 *   %rdx  scratch count
 *   %ymm13 alpha broadcast, %ymm14 beta broadcast,
 *   %ymm15 p = alpha*A[i][k] broadcast, %ymm0-%ymm2 scratch
 */

    .text
    .globl  gemm
    .type   gemm, @function

gemm:
    endbr64

    /* save callee-saved registers, reserve stack (keeps %rsp aligned) */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    /* stack slots: 0(%rsp)=alpha  8(%rsp)=beta  16(%rsp)=scratch p */
    vmovsd  %xmm0, (%rsp)
    vmovsd  %xmm1, 8(%rsp)
    vbroadcastsd (%rsp), %ymm13     /* %ymm13 = alpha                */
    vbroadcastsd 8(%rsp), %ymm14    /* %ymm14 = beta                 */

    movq    %rsi, %r13              /* %r13 = nj                     */
    movq    %rdx, %rbp
    shlq    $3, %rbp                /* %rbp = nk*8 (A row stride)    */
    movq    %rsi, %r14
    shlq    $3, %r14                /* %r14 = nj*8 (C/B row stride)  */
    imulq   %rsi, %rdx              /* %rdx = nk*nj                  */
    leaq    (%r9,%rdx,8), %r15      /* one past the end of B         */

    movq    %rcx, %rbx              /* %rbx = C row 0                */
    movq    %r8,  %r12              /* %r12 = A row 0                */
    /* %rdi = ni (rows remaining) */

    testq   %rdi, %rdi
    je      .Ldone

/* ----------------------------- row loop --------------------------- */
.Lrow:
    /* ---- scale current row of C by beta ---- */
    movq    %r13, %rax              /* element count = nj            */
    movq    %rbx, %r10              /* -> C row                      */
    cmpq    $8, %rax
    jb      .Ls4
.Ls8:
    vmulpd  (%r10), %ymm14, %ymm0
    vmulpd  32(%r10), %ymm14, %ymm1
    vmovupd %ymm0, (%r10)
    vmovupd %ymm1, 32(%r10)
    addq    $64, %r10
    subq    $8, %rax
    cmpq    $8, %rax
    jae     .Ls8
.Ls4:
    cmpq    $4, %rax
    jb      .Lstail
.Ls4l:
    vmulpd  (%r10), %ymm14, %ymm0
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Ls4l
.Lstail:
    testq   %rax, %rax
    je      .Lsdone
.Lssc:
    vmulsd  (%r10), %xmm14, %xmm0   /* low lane of %ymm14 = beta     */
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jne     .Lssc
.Lsdone:

    /* ---- k loop: C row += alpha*A[i][k] * B row, vectorized over j ---- */
    movq    %r12, %r11              /* -> A[i][k]                    */
    movq    %r9,  %rax              /* -> B[k][0]                    */

.Lk:
    vmulsd  (%r11), %xmm13, %xmm0   /* p = alpha * A[i][k]           */
    vmovsd  %xmm0, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm15   /* %ymm15 = p in every lane      */
    addq    $8, %r11

    movq    %rbx, %r10              /* -> C row                      */
    movq    %r13, %rdx              /* j count                       */
    cmpq    $8, %rdx
    jb      .Lj4
.Lj8:
    vmovupd (%r10), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd 32(%r10), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  (%rax), %ymm1, %ymm1
    vaddpd  32(%rax), %ymm2, %ymm2
    vmovupd %ymm1, (%r10)
    vmovupd %ymm2, 32(%r10)
    addq    $64, %r10
    addq    $64, %rax
    subq    $8, %rdx
    cmpq    $8, %rdx
    jae     .Lj8
.Lj4:
    cmpq    $4, %rdx
    jb      .Ljtail
.Lj4l:
    vmovupd (%r10), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  (%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%r10)
    addq    $32, %r10
    addq    $32, %rax
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lj4l
.Ljtail:
    testq   %rdx, %rdx
    je      .Ljdone
.Ljsc:
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  (%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    addq    $8, %r10
    addq    $8, %rax
    decq    %rdx
    jne     .Ljsc
.Ljdone:

    cmpq    %r15, %rax              /* all nk rows of B processed?   */
    jb      .Lk

    /* advance to the next row */
    addq    %rbp, %r12              /* next row of A                 */
    addq    %r14, %rbx              /* next row of C                 */
    decq    %rdi
    jne     .Lrow

.Ldone:
    vzeroupper
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
