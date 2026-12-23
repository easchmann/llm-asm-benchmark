/*
 * mm2: compute D = alpha * A * B * C + beta * D
 * using temporary matrix tmp for A*B (size ni x nj)
 *
 * Arguments (System V AMD64 ABI):
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8  = tmp (ni*nj), r9  = A (ni*nk)
 *   stack: B (nk*nj), C (nj*nl), D (ni*nl)  [in that order]
 *
 * All matrices are row-major, double precision.
 * Uses AVX2 (YMM, 4 doubles per vector).
 */
    .text
    .globl mm2
    .type mm2, @function
    .align 16
mm2:
    /* prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* save stack arguments */
    movq    48(%rsp), %r10      /* B */
    movq    56(%rsp), %r11      /* C */
    movq    64(%rsp), %r12      /* D */

    /* keep sizes in callee-saved regs */
    movq    %rdi, %r13          /* ni */
    movq    %rsi, %r14          /* nj */
    movq    %rdx, %r15          /* nk */
    movq    %rcx, %rbp          /* nl */

    /* broadcast alpha and beta to YMM */
    vbroadcastsd  %xmm0, %ymm0          /* ymm0 = alpha */
    vbroadcastsd  %xmm1, %ymm1          /* ymm1 = beta  */

    /* pointers */
    movq    %r8,  %r8         /* tmp */
    movq    %r9,  %r9         /* A  */

    /* ==================== Phase 1: tmp = alpha * A * B ==================== */
    /* tmp is ni x nj, A is ni x nk, B is nk x nj */
    xorq    %rax, %rax                    /* i = 0 */
.loop_i_outer:
    cmpq    %r13, %rax
    jge     .done_phase1

    /* tmp_row = tmp + i*nj */
    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%r8,%rbx,8), %r8_tmp         /* r8_tmp = &tmp[i*nj] */

    /* A_row = A + i*nk */
    movq    %rax, %rbx
    imulq   %r15, %rbx
    leaq    (%r9,%rbx,8), %r9_A           /* r9_A = &A[i*nk] */

    xorq    %rbx, %rbx                    /* k = 0 */
.loop_k:
    cmpq    %r15, %rbx
    jge     .next_i_outer

    /* load A[i,k] and broadcast */
    vmovsd  (%r9_A,%rbx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2             /* ymm2 = A[i,k] */

    /* B_row = B + k*nj */
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    leaq    (%r10,%rcx,8), %r10_B         /* r10_B = &B[k*nj] */

    /* inner loop over j, vectorized by 4 */
    xorq    %rcx, %rcx                    /* j = 0 */
.loop_j_vec:
    leaq    4(%rcx), %rdx
    cmpq    %r14, %rdx
    jg      .loop_j_scalar

    /* load B[k, j:j+4] */
    vmovupd (%r10_B,%rcx,8), %ymm3
    /* tmp[i, j:j+4] += alpha * A[i,k] * B[k, j:j+4] */
    vmulpd  %ymm3, %ymm2, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  (%r8_tmp,%rcx,8), %ymm4, %ymm5
    vmovupd %ymm5, (%r8_tmp,%rcx,8)

    addq    $4, %rcx
    jmp     .loop_j_vec

.loop_j_scalar:
    cmpq    %r14, %rcx
    jge     .next_k
    /* scalar tail */
    vmovsd  (%r10_B,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%r8_tmp,%rcx,8), %xmm4, %xmm5
    vmovsd  %xmm5, (%r8_tmp,%rcx,8)
    incq    %rcx
    jmp     .loop_j_scalar

.next_k:
    incq    %rbx
    jmp     .loop_k

.next_i_outer:
    incq    %rax
    jmp     .loop_i_outer

.done_phase1:
    /* ==================== Phase 2: D = tmp * C + beta * D ==================== */
    /* tmp is ni x nj, C is nj x nl, D is ni x nl */
    xorq    %rax, %rax                    /* i = 0 */
.loop_i_outer2:
    cmpq    %r13, %rax
    jge     .done_phase2

    /* tmp_row = tmp + i*nj */
    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%r8,%rbx,8), %r8_tmp         /* r8_tmp = &tmp[i*nj] */

    /* D_row = D + i*nl */
    movq    %rax, %rbx
    imulq   %rbp, %rbx
    leaq    (%r12,%rbx,8), %r12_D         /* r12_D = &D[i*nl] */

    xorq    %rbx, %rbx                    /* j = 0 */
.loop_j_outer:
    cmpq    %r14, %rbx
    jge     .next_i_outer2

    /* load tmp[i,j] and broadcast */
    vmovsd  (%r8_tmp,%rbx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2             /* ymm2 = tmp[i,j] */

    /* C_row = C + j*nl */
    movq    %rbx, %rcx
    imulq   %rbp, %rcx
    leaq    (%r11,%rcx,8), %r11_C         /* r11_C = &C[j*nl] */

    /* inner loop over l, vectorized by 4 */
    xorq    %rcx, %rcx                    /* l = 0 */
.loop_l_vec:
    leaq    4(%rcx), %rdx
    cmpq    %rbp, %rdx
    jg      .loop_l_scalar

    /* load C[j, l:l+4] */
    vmovupd (%r11_C,%rcx,8), %ymm3
    /* D[i, l:l+4] += tmp[i,j] * C[j, l:l+4] */
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  (%r12_D,%rcx,8), %ymm4, %ymm5
    vmovupd %ymm5, (%r12_D,%rcx,8)

    addq    $4, %rcx
    jmp     .loop_l_vec

.loop_l_scalar:
    cmpq    %rbp, %rcx
    jge     .next_j_outer
    /* scalar tail */
    vmovsd  (%r11_C,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  (%r12_D,%rcx,8), %xmm4, %xmm5
    vmovsd  %xmm5, (%r12_D,%rcx,8)
    incq    %rcx
    jmp     .loop_l_scalar

.next_j_outer:
    incq    %rbx
    jmp     .loop_j_outer

.next_i_outer2:
    incq    %rax
    jmp     .loop_i_outer2

.done_phase2:
    /* ==================== Scale D by beta ==================== */
    xorq    %rax, %rax                    /* i = 0 */
.loop_i_scale:
    cmpq    %r13, %rax
    jge     .done_scale

    /* D_row = D + i*nl */
    movq    %rax, %rbx
    imulq   %rbp, %rbx
    leaq    (%r12,%rbx,8), %r12_D

    xorq    %rbx, %rbx                    /* l = 0 */
.loop_l_scale_vec:
    leaq    4(%rbx), %rcx
    cmpq    %rbp, %rcx
    jg      .loop_l_scale_scalar

    vmovupd (%r12_D,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12_D,%rbx,8)

    addq    $4, %rbx
    jmp     .loop_l_scale_vec

.loop_l_scale_scalar:
    cmpq    %rbp, %rbx
    jge     .next_i_scale
    vmovsd  (%r12_D,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12_D,%rbx,8)
    incq    %rbx
    jmp     .loop_l_scale_scalar

.next_i_scale:
    incq    %rax
    jmp     .loop_i_scale

.done_scale:
    /* epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
