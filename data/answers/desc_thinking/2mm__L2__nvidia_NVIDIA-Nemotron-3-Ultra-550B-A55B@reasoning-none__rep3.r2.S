/*
 * mm2: compute D = alpha * A * B * C + beta * D
 * using temporary matrix tmp for alpha*A*B (size ni x nj)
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

    /* save stack arguments (after 6 pushes = 48 bytes) */
    movq    96(%rsp), %r10      /* B */
    movq    104(%rsp), %r11     /* C */
    movq    112(%rsp), %r12     /* D */

    /* keep sizes in callee-saved regs */
    movq    %rdi, %r13          /* ni */
    movq    %rsi, %r14          /* nj */
    movq    %rdx, %r15          /* nk */
    movq    %rcx, %rbp          /* nl */

    /* broadcast alpha and beta to YMM */
    vbroadcastsd  %xmm0, %ymm0          /* ymm0 = alpha */
    vbroadcastsd  %xmm1, %ymm1          /* ymm1 = beta  */

    /* ==================== Phase 1: tmp = alpha * A * B ==================== */
    /* tmp is ni x nj, A is ni x nk, B is nk x nj */
    /* Initialize tmp to zero */
    xorq    %rax, %rax                    /* i = 0 */
.init_tmp_i:
    cmpq    %r13, %rax
    jge     .init_tmp_done
    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%r8,%rbx,8), %rdi            /* rdi = &tmp[i*nj] */
    xorq    %rbx, %rbx                    /* j = 0 */
.init_tmp_j_vec:
    leaq    4(%rbx), %rcx
    cmpq    %r14, %rcx
    jg      .init_tmp_j_scalar
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rbx,8)
    addq    $4, %rbx
    jmp     .init_tmp_j_vec
.init_tmp_j_scalar:
    cmpq    %r14, %rbx
    jge     .init_tmp_next_i
    vxorpd  %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rbx,8)
    incq    %rbx
    jmp     .init_tmp_j_scalar
.init_tmp_next_i:
    incq    %rax
    jmp     .init_tmp_i
.init_tmp_done:

    /* Compute tmp = alpha * A * B */
    xorq    %rax, %rax                    /* i = 0 */
.loop_i_outer:
    cmpq    %r13, %rax
    jge     .done_phase1

    /* tmp_row = tmp + i*nj */
    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%r8,%rbx,8), %rdi            /* rdi = &tmp[i*nj] */

    /* A_row = A + i*nk */
    movq    %rax, %rbx
    imulq   %r15, %rbx
    leaq    (%r9,%rbx,8), %rsi            /* rsi = &A[i*nk] */

    xorq    %rbx, %rbx                    /* k = 0 */
.loop_k:
    cmpq    %r15, %rbx
    jge     .next_i_outer

    /* load A[i,k] and broadcast */
    vmovsd  (%rsi,%rbx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2             /* ymm2 = A[i,k] */

    /* B_row = B + k*nj */
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    leaq    (%r10,%rcx,8), %rdx           /* rdx = &B[k*nj] */

    /* inner loop over j, vectorized by 4 */
    xorq    %rcx, %rcx                    /* j = 0 */
.loop_j_vec:
    leaq    4(%rcx), %rax
    cmpq    %r14, %rax
    jg      .loop_j_scalar

    /* load B[k, j:j+4] */
    vmovupd (%rdx,%rcx,8), %ymm3
    /* tmp[i, j:j+4] += alpha * A[i,k] * B[k, j:j+4] */
    vmulpd  %ymm3, %ymm2, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  (%rdi,%rcx,8), %ymm4, %ymm5
    vmovupd %ymm5, (%rdi,%rcx,8)

    addq    $4, %rcx
    jmp     .loop_j_vec

.loop_j_scalar:
    cmpq    %r14, %rcx
    jge     .next_k
    /* scalar tail */
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%rdi,%rcx,8), %xmm4, %xmm5
    vmovsd  %xmm5, (%rdi,%rcx,8)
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
    /* Initialize D = beta * D (D is input/output) */
    xorq    %rax, %rax                    /* i = 0 */
.scale_D_i:
    cmpq    %r13, %rax
    jge     .scale_D_done
    movq    %rax, %rbx
    imulq   %rbp, %rbx
    leaq    (%r12,%rbx,8), %rdi           /* rdi = &D[i*nl] */
    xorq    %rbx, %rbx                    /* l = 0 */
.scale_D_l_vec:
    leaq    4(%rbx), %rcx
    cmpq    %rbp, %rcx
    jg      .scale_D_l_scalar
    vmovupd (%rdi,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rbx,8)
    addq    $4, %rbx
    jmp     .scale_D_l_vec
.scale_D_l_scalar:
    cmpq    %rbp, %rbx
    jge     .scale_D_next_i
    vmovsd  (%rdi,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rbx,8)
    incq    %rbx
    jmp     .scale_D_l_scalar
.scale_D_next_i:
    incq    %rax
    jmp     .scale_D_i
.scale_D_done:

    /* Accumulate tmp * C into D */
    xorq    %rax, %rax                    /* i = 0 */
.loop_i_outer2:
    cmpq    %r13, %rax
    jge     .done_phase2

    /* tmp_row = tmp + i*nj */
    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%r8,%rbx,8), %rdi            /* rdi = &tmp[i*nj] */

    /* D_row = D + i*nl */
    movq    %rax, %rbx
    imulq   %rbp, %rbx
    leaq    (%r12,%rbx,8), %rsi           /* rsi = &D[i*nl] */

    xorq    %rbx, %rbx                    /* j = 0 */
.loop_j_outer:
    cmpq    %r14, %rbx
    jge     .next_i_outer2

    /* load tmp[i,j] and broadcast */
    vmovsd  (%rdi,%rbx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2             /* ymm2 = tmp[i,j] */

    /* C_row = C + j*nl */
    movq    %rbx, %rcx
    imulq   %rbp, %rcx
    leaq    (%r11,%rcx,8), %rdx           /* rdx = &C[j*nl] */

    /* inner loop over l, vectorized by 4 */
    xorq    %rcx, %rcx                    /* l = 0 */
.loop_l_vec:
    leaq    4(%rcx), %rax
    cmpq    %rbp, %rax
    jg      .loop_l_scalar

    /* load C[j, l:l+4] */
    vmovupd (%rdx,%rcx,8), %ymm3
    /* D[i, l:l+4] += tmp[i,j] * C[j, l:l+4] */
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  (%rsi,%rcx,8), %ymm4, %ymm5
    vmovupd %ymm5, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .loop_l_vec

.loop_l_scalar:
    cmpq    %rbp, %rcx
    jge     .next_j_outer
    /* scalar tail */
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  (%rsi,%rcx,8), %xmm4, %xmm5
    vmovsd  %xmm5, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .loop_l_scalar

.next_j_outer:
    incq    %rbx
    jmp     .loop_j_outer

.next_i_outer2:
    incq    %rax
    jmp     .loop_i_outer2

.done_phase2:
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
