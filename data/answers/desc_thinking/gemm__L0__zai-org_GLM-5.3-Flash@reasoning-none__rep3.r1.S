/*
 * gemm.S -- x86-64 System V, GNU assembler (AT&T syntax)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, row-major (index i*c + j).
 * For every row i of C:
 *     C_row *= beta;
 *     for k: C_row += alpha * A[i][k] * B_row;   (in k order, per element)
 *
 * The per-element floating-point sequence round(alpha*A), then
 * round(p*B), then round(C + p*B) matches the C reference loop exactly
 * (no FMA contraction).  Only AVX (VEX-256) plus SSE2/GPR moves are
 * used: no AVX-512, no AVX2-only instructions, no calls.
 * ymm0-3 scratch; ymm13 = alpha, ymm14 = beta, ymm15 = alpha*A[i][k].
 *
 * Entry registers: %rdi=ni %rsi=nj %rdx=nk %xmm0=alpha %xmm1=beta
 *                  %rcx=C %r8=A %r9=B
 */

    .text
    .globl  gemm
    .type   gemm, @function

gemm:
    endbr64

    /* save callee-saved registers; frame stays 16-byte aligned */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $72, %rsp

    /* stack slots:  0..31(%rsp)   broadcast scratch (shared)
                     32..63(%rsp) beta stored 4x
                     64(%rsp)     saved copy of nk               */

    movq    %rdx, 64(%rsp)          /* remember nk (rdx intact)      */
    movq    %rcx, %rbx              /* rbx = current row of C        */
    movq    %r8,  %r12              /* r12 = current row of A        */

    /* ymm13 = alpha in all four lanes */
    vmovsd  %xmm0, (%rsp)
    movq    (%rsp), %rcx
    movq    %rcx, 8(%rsp)
    movq    %rcx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    vmovups (%rsp), %ymm13

    /* ymm14 = beta in all four lanes */
    vmovsd  %xmm1, 32(%rsp)
    movq    32(%rsp), %rcx
    movq    %rcx, 40(%rsp)
    movq    %rcx, 48(%rsp)
    movq    %rcx, 56(%rsp)
    vmovups 32(%rsp), %ymm14

    movq    %rsi, %r13              /* r13 = nj                      */
    movq    %rsi, %rbp
    shlq    $3, %rbp                /* rbp = nj*8 (C/B row stride)   */
    movq    %rdx, %r14
    shlq    $3, %r14                /* r14 = nk*8 (A row stride)     */

    testq   %rdi, %rdi              /* ni (>= 1, guarded anyway)     */
    je      .Ldone

.Lrow:
    /* ---- scale current C row by beta (single rounding per element) */
    movq    %r13, %rax              /* element count = nj            */
    movq    %rbx, %r10              /* -> C row                      */
    cmpq    $4, %rax
    jb      .Lb_tail
.Lb_4:
    vmulpd  (%r10), %ymm14, %ymm0
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lb_4
.Lb_tail:
    testq   %rax, %rax
    je      .Lb_done
.Lb_s:
    vmulsd  (%r10), %xmm14, %xmm0   /* low lane of ymm14 = beta      */
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jne     .Lb_s
.Lb_done:

    /* ---- k loop: C row += p * B[k][j], p = alpha*A[i][k] ---------- */
    movq    %r12, %r11              /* -> A[i][k]                    */
    movq    %r9,  %rax              /* -> B[k][0]                    */
    movq    64(%rsp), %r15          /* k = nk                        */
.Lk:
    vmulsd  (%r11), %xmm13, %xmm0   /* p = alpha * A[i][k] (rounded) */
    vmovsd  %xmm0, (%rsp)
    movq    (%rsp), %rcx
    movq    %rcx, 8(%rsp)
    movq    %rcx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    vmovups (%rsp), %ymm15          /* p in all four lanes           */
    addq    $8, %r11                /* next A element                */

    movq    %rbx, %r10              /* -> C row                      */
    movq    %r13, %rdx              /* element count = nj            */
    cmpq    $4, %rdx
    jb      .Lj_tail
.Lj_4:
    vmovupd (%r10), %ymm1           /* C[j] .. C[j+3]                */
    vmovupd (%rax), %ymm2           /* B[k][j] .. B[k][j+3]          */
    vmulpd  %ymm15, %ymm2, %ymm2    /* q = p*B        (one rounding) */
    vaddpd  %ymm2, %ymm1, %ymm1     /* C + q          (one rounding) */
    vmovupd %ymm1, (%r10)
    addq    $32, %r10
    addq    $32, %rax
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lj_4
.Lj_tail:
    testq   %rdx, %rdx
    je      .Lj_done
.Lj_s:
    vmovsd  (%r10), %xmm1           /* C[j]                          */
    vmovsd  (%rax), %xmm2           /* B[k][j]                       */
    vmulsd  %xmm15, %xmm2, %xmm2    /* q = p*B                       */
    vaddsd  %xmm2, %xmm1, %xmm1     /* C + q                         */
    vmovsd  %xmm1, (%r10)
    addq    $8, %r10
    addq    $8, %rax
    decq    %rdx
    jne     .Lj_s
.Lj_done:

    decq    %r15
    jne     .Lk                     /* next k (rax now at next B row) */

    addq    %r14, %r12              /* next row of A                 */
    addq    %rbp, %rbx              /* next row of C                 */
    decq    %rdi
    jne     .Lrow

.Ldone:
    vzeroupper
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
