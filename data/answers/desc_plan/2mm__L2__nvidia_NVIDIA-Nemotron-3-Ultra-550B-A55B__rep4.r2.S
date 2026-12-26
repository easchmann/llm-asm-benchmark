/*
 * mm2 - Matrix multiplication: D = alpha * A * B * C + beta * D
 * x86-64 AVX2 implementation
 */

.text
.global mm2
.type mm2, @function
mm2:
    /* ============================================================
     * Prologue: save callee-saved registers, align stack
     * ============================================================ */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* 16-byte alignment */

    /* ============================================================
     * Load stack arguments (B, C, D)
     * Stack layout after pushes (6*8=48) and sub 8:
     *   rsp+56: return address
     *   rsp+64: B (1st stack arg)
     *   rsp+72: C (2nd stack arg)
     *   rsp+80: D (3rd stack arg)
     * ============================================================ */
    movq    64(%rsp), %r10          /* B */
    movq    72(%rsp), %r11          /* C */
    movq    80(%rsp), %r9           /* D */

    /* ============================================================
     * Copy integer arguments to callee-saved registers
     * ============================================================ */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */

    /* ============================================================
     * Copy pointer arguments
     * ============================================================ */
    movq    %r8, %rbx               /* tmp base */
    movq    %r9, %rbp               /* A base */

    /* ============================================================
     * Broadcast scalars to vector registers
     * ============================================================ */
    vbroadcastsd    %xmm0, %ymm0    /* alpha (ymm0) */
    vbroadcastsd    %xmm1, %ymm1    /* beta  (ymm1) */
    vxorpd          %ymm2, %ymm2, %ymm2   /* zero vector (ymm2) */

    /* ============================================================
     * PHASE 1: Zero tmp (ni x nj)
     * tmp is row-major, ni rows, nj columns
     * Vectorised by 4 (AVX2, 256-bit = 4 doubles)
     * ============================================================ */
    xorq    %rdi, %rdi              /* i = 0 */
.L_phase1_outer:
    cmpq    %r12, %rdi
    jge     .L_phase1_done

    /* tmp_row_ptr = tmp + i * nj * 8 */
    movq    %rdi, %rdx
    imulq   %r13, %rdx              /* rdx = i * nj */
    leaq    (%rbx,%rdx,8), %rdx     /* rdx = tmp + i*nj*8 */

    xorq    %rsi, %rsi              /* j = 0 */
    movq    %r13, %rcx
    andq    $-4, %rcx               /* vector limit: nj & -4 */

.L_phase1_vec:
    cmpq    %rcx, %rsi
    jge     .L_phase1_scalar
    vmovupd %ymm2, (%rdx,%rsi,8)    /* store 4 zeros */
    addq    $4, %rsi
    jmp     .L_phase1_vec

.L_phase1_scalar:
    cmpq    %r13, %rsi
    jge     .L_phase1_next_i
    movsd   %xmm2, (%rdx,%rsi,8)    /* scalar zero store */
    incq    %rsi
    jmp     .L_phase1_scalar

.L_phase1_next_i:
    incq    %rdi
    jmp     .L_phase1_outer

.L_phase1_done:

    /* ============================================================
     * PHASE 2: tmp = alpha * A * B   (rank-1 update per k)
     * A: ni x nk, B: nk x nj, tmp: ni x nj
     * For each k:
     *   for each i: tmp[i,:] += alpha * A[i,k] * B[k,:]
     * Vectorised over j (nj)
     * ============================================================ */

    /* Save r9 (D base) and r15 (nl) on stack - clobbered in this phase */
    pushq   %r9
    pushq   %r15

    /* Precompute strides (bytes) */
    movq    %r13, %r9               /* nj */
    shlq    $3, %r9                 /* r9 = tmp_row_stride = nj * 8 */
    movq    %r9, %r8                /* r8 = B_row_stride = nj * 8 */
    movq    %r14, %r10              /* nk */
    shlq    $3, %r10                /* r10 = A_row_stride = nk * 8 */

    /* B_row_ptr starts at B base (in r10 originally, but r10 now A_row_stride) */
    /* B base is in r10 (from stack load), but we overwrote r10. Need to reload B. */
    movq    64(%rsp), %rsi          /* B base -> rsi (B_row_ptr) */

    /* Vector limit for j loop */
    movq    %r13, %r15
    andq    $-4, %r15               /* r15 = nj_vec_limit = nj & -4 */

    xorq    %rcx, %rcx              /* k = 0 */
.L_phase2_k:
    cmpq    %r14, %rcx
    jge     .L_phase2_k_done

    /* A_row_ptr = A base */
    movq    %rbp, %rdx
    /* tmp_row_ptr = tmp base */
    movq    %rbx, %r11              /* use r11 for tmp_row_ptr */

    xorq    %rdi, %rdi              /* i = 0 */
.L_phase2_i:
    cmpq    %r12, %rdi
    jge     .L_phase2_i_done

    /* Load A[i,k] = A[i*nk + k] */
    movsd   (%rdx,%rcx,8), %xmm3    /* A[i*nk + k] */
    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm3, %xmm3     /* alpha * A[i,k] */
    vbroadcastsd %xmm3, %ymm3       /* broadcast to ymm3 */

    xorq    %rax, %rax              /* j = 0 */
.L_phase2_j_vec:
    cmpq    %r15, %rax
    jge     .L_phase2_j_scalar

    /* Load B[k,j:j+4] */
    vmovupd (%rsi,%rax,8), %ymm4
    /* Load tmp[i,j:j+4] */
    vmovupd (%r11,%rax,8), %ymm5
    /* tmp += alpha*A[i,k] * B[k,j:j+4] */
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_phase2_j_vec

.L_phase2_j_scalar:
    cmpq    %r13, %rax
    jge     .L_phase2_j_done

    /* Scalar cleanup */
    movsd   (%rsi,%rax,8), %xmm4    /* B[k,j] */
    mulsd   %xmm3, %xmm4            /* alpha*A[i,k] * B[k,j] */
    addsd   (%r11,%rax,8), %xmm4    /* + tmp[i,j] */
    movsd   %xmm4, (%r11,%rax,8)    /* store */
    incq    %rax
    jmp     .L_phase2_j_scalar

.L_phase2_j_done:
    /* Next row of A and tmp */
    addq    %r10, %rdx              /* A_row_ptr += nk*8 */
    addq    %r9, %r11               /* tmp_row_ptr += nj*8 */
    incq    %rdi
    jmp     .L_phase2_i

.L_phase2_i_done:
    /* Next row of B */
    addq    %r8, %rsi               /* B_row_ptr += nj*8 */
    incq    %rcx
    jmp     .L_phase2_k

.L_phase2_k_done:
    /* Restore r15 (nl) and r9 (D base) */
    popq    %r15
    popq    %r9

    /* ============================================================
     * PHASE 3: D = beta * D + tmp * C
     * tmp: ni x nj, C: nj x nl, D: ni x nl
     * For each i:
     *   for each l (vectorised by 4):
     *     D[i,l:l+4] = beta*D[i,l:l+4] + sum_j tmp[i,j] * C[j,l:l+4]
     * ============================================================ */

    /* Precompute strides */
    movq    %r13, %r8               /* nj */
    shlq    $3, %r8                 /* r8 = tmp_row_stride = nj * 8 */
    movq    %r15, %r10              /* nl */
    shlq    $3, %r10                /* r10 = C_row_stride = D_row_stride = nl * 8 */

    /* Vector limit for l loop */
    movq    %r15, %r14
    andq    $-4, %r14               /* r14 = nl_vec_limit = nl & -4 */

    /* tmp_row_ptr starts at tmp base */
    movq    %rbx, %rdx
    /* D_row_ptr starts at D base */
    movq    %r9, %rcx

    xorq    %rdi, %rdi              /* i = 0 */
.L_phase3_i:
    cmpq    %r12, %rdi
    jge     .L_phase3_done

    xorq    %rsi, %rsi              /* l_base = 0 */
.L_phase3_l_vec:
    cmpq    %r14, %rsi
    jge     .L_phase3_l_scalar

    /* Load D[i, l_base:l_base+4] */
    vmovupd (%rcx,%rsi,8), %ymm4
    /* Scale by beta */
    vmulpd  %ymm1, %ymm4, %ymm4     /* beta * D */

    /* C_row_ptr = C base */
    movq    %r11, %rbp

    xorq    %rax, %rax              /* j = 0 */
.L_phase3_j:
    cmpq    %r13, %rax
    jge     .L_phase3_j_done

    /* Load tmp[i,j] and broadcast */
    vmovsd  (%rdx,%rax,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    /* Load C[j, l_base:l_base+4] */
    vmovupd (%rbp,%rsi,8), %ymm6

    /* Accumulate: D += tmp[i,j] * C[j, l_base:l_base+4] */
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    /* Next row of C */
    addq    %r10, %rbp              /* C_row_ptr += nl*8 */
    incq    %rax
    jmp     .L_phase3_j

.L_phase3_j_done:
    /* Store result to D[i, l_base:l_base+4] */
    vmovupd %ymm4, (%rcx,%rsi,8)

    addq    $4, %rsi
    jmp     .L_phase3_l_vec

.L_phase3_l_scalar:
    cmpq    %r15, %rsi
    jge     .L_phase3_l_done

    /* Scalar version for remaining l */
    movsd   (%rcx,%rsi,8), %xmm4    /* D[i,l] */
    mulsd   %xmm1, %xmm4            /* beta * D[i,l] */

    movq    %r11, %rbp              /* C_row_ptr = C base */
    xorq    %rax, %rax              /* j = 0 */
.L_phase3_j_scalar:
    cmpq    %r13, %rax
    jge     .L_phase3_j_scalar_done

    movsd   (%rdx,%rax,8), %xmm5    /* tmp[i,j] */
    mulsd   (%rbp,%rsi,8), %xmm5    /* tmp[i,j] * C[j,l] */
    addsd   %xmm5, %xmm4            /* accumulate */

    addq    %r10, %rbp              /* next C row */
    incq    %rax
    jmp     .L_phase3_j_scalar

.L_phase3_j_scalar_done:
    movsd   %xmm4, (%rcx,%rsi,8)    /* store D[i,l] */

    incq    %rsi
    jmp     .L_phase3_l_scalar

.L_phase3_l_done:
    /* Next row of tmp and D */
    addq    %r8, %rdx               /* tmp_row_ptr += nj*8 */
    addq    %r10, %rcx              /* D_row_ptr += nl*8 */
    incq    %rdi
    jmp     .L_phase3_i

.L_phase3_done:

    /* ============================================================
     * Epilogue
     * ============================================================ */
    addq    $8, %rsp                /* remove alignment padding */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
