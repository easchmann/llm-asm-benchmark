/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * System V AMD64 ABI register mapping:
 *   rdi  = ni
 *   rsi  = nj
 *   rdx  = nk
 *   rcx  = nl
 *   xmm0 = alpha
 *   xmm1 = beta
 *   r8   = tmp   (ni x nj)
 *   r9   = A     (ni x nk)
 *  [rsp+8]  = B   (nk x nj)
 *  [rsp+16] = C   (nj x nl)
 *  [rsp+24] = D   (ni x nl)
 *
 * Row-major layout: element (i, j) of a matrix with C columns at i*C + j.
 */

.section .text
.align 16
.global mm2
.type   mm2, @function

mm2:
    /* ------------------------------------------------------------ *
     * Prologue – save callee-saved registers                         *
     * ------------------------------------------------------------ */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------ *
     * Copy arguments to stable registers                            *
     * ------------------------------------------------------------ */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* nl */

    vmovapd %xmm0, %xmm6      /* alpha */
    vmovapd %xmm1, %xmm7      /* beta */

    movq    %r8,  %r8         /* tmp */
    movq    %r9,  %r9         /* A */
    movq    48(%rsp), %r10    /* B */
    movq    56(%rsp), %r11    /* C */
    movq    64(%rsp), %rax    /* D */

    /* ------------------------------------------------------------ *
     * Broadcast constants                                           *
     * ------------------------------------------------------------ */
    vbroadcastsd %xmm6, %ymm6     /* ymm6 = [alpha, alpha, alpha, alpha] */
    vbroadcastsd %xmm7, %ymm7     /* ymm7 = [beta,  beta,  beta,  beta]  */

    /* ============================================================= *
     * PHASE 1: tmp = alpha * A * B   (ni x nj)                      *
     *   for i in 0..ni-1                                            *
     *     tmp[i][:] = 0                                             *
     *     for k in 0..nk-1                                          *
     *       aik = alpha * A[i][k]                                   *
     *       for j in 0..nj-1 (vectorized by 4)                      *
     *         tmp[i][j] += aik * B[k][j]                            *
     * ============================================================= */

    xorq    %rdi, %rdi            /* i = 0 */
.L_phase1_i_loop:
    cmpq    %r12, %rdi
    jge     .L_phase1_done

    /* Address of A[i][0] */
    imulq   %r14, %rdi            /* rdi = i * nk */
    leaq    (%r9, %rdi, 8), %rbp  /* rbp = &A[i][0] */

    /* Address of tmp[i][0] and zero it */
    movq    %rdi, %rax
    xorq    %rdx, %rdx
    divq    %r14                /* rax = i */
    imulq   %r13, %rax          /* rax = i * nj */
    leaq    (%r8, %rax, 8), %rsi  /* rsi = &tmp[i][0] */

    /* Zero tmp[i][:] */
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.L_phase1_zero_vec:
    leaq    (%rcx, %rcx, 4), %rbx
    cmpq    %r13, %rbx
    jge     .L_phase1_zero_vec_done
    vmovupd %ymm0, (%rsi, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_phase1_zero_vec
.L_phase1_zero_vec_done:
    movq    %rcx, %rbx
.L_phase1_zero_scalar:
    cmpq    %r13, %rbx
    jge     .L_phase1_zero_scalar_done
    vmovsd  %xmm0, (%rsi, %rbx, 8)
    incq    %rbx
    jmp     .L_phase1_zero_scalar
.L_phase1_zero_scalar_done:

    xorq    %rdx, %rdx            /* k = 0 */
.L_phase1_k_loop:
    cmpq    %r14, %rdx
    jge     .L_phase1_k_done

    /* Load alpha * A[i][k] */
    vmovsd  (%rbp, %rdx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0       /* ymm0 = alpha * A[i][k] */

    /* Address of B[k][0] */
    imulq   %r13, %rdx            /* rdx = k * nj */
    leaq    (%r10, %rdx, 8), %rcx /* rcx = &B[k][0] */

    /* Vector loop over j (step 4) */
    xorq    %rax, %rax            /* j = 0 */
.L_phase1_j_vec:
    leaq    (%rax, %rax, 4), %rbx     /* rbx = j * 4 */
    cmpq    %r13, %rbx
    jge     .L_phase1_j_vec_done

    vmovupd (%rcx, %rax, 8), %ymm1    /* B[k][j:j+3] */
    vmovupd (%rsi, %rax, 8), %ymm2    /* tmp[i][j:j+3] */
    vfmadd231pd %ymm1, %ymm0, %ymm2   /* tmp += aik * B */
    vmovupd %ymm2, (%rsi, %rax, 8)

    addq    $4, %rax
    jmp     .L_phase1_j_vec
.L_phase1_j_vec_done:

    /* Scalar remainder for j */
    movq    %rax, %rbx
.L_phase1_j_scalar:
    cmpq    %r13, %rbx
    jge     .L_phase1_j_scalar_done

    vmovsd  (%rcx, %rbx, 8), %xmm1    /* B[k][j] */
    vmulsd  %xmm0, %xmm1, %xmm1       /* aik * B[k][j] */
    vmovsd  (%rsi, %rbx, 8), %xmm2    /* tmp[i][j] */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi, %rbx, 8)

    incq    %rbx
    jmp     .L_phase1_j_scalar
.L_phase1_j_scalar_done:

    /* Next k */
    incq    %rdx
    jmp     .L_phase1_k_loop
.L_phase1_k_done:

    /* Next i */
    movq    %rdi, %rax
    xorq    %rdx, %rdx
    divq    %r14                /* rax = i */
    incq    %rax
    movq    %rax, %rdi
    jmp     .L_phase1_i_loop
.L_phase1_done:

    /* ============================================================= *
     * PHASE 2: D = beta*D + tmp * C   (ni x nl)                     *
     *   for i in 0..ni-1                                            *
     *     D[i][:] *= beta                                           *
     *     for k in 0..nj-1                                          *
     *       tik = tmp[i][k]                                         *
     *       for j in 0..nl-1 (vectorized by 4)                      *
     *         D[i][j] += tik * C[k][j]                              *
     * ============================================================= */

    xorq    %rdi, %rdi            /* i = 0 */
.L_phase2_i_loop:
    cmpq    %r12, %rdi
    jge     .L_phase2_done

    /* Address of D[i][0] */
    imulq   %r15, %rdi            /* rdi = i * nl */
    leaq    (%rax, %rdi, 8), %rbp  /* rbp = &D[i][0] */

    /* Scale D[i][:] by beta (vectorized by 4) */
    xorq    %rcx, %rcx            /* j = 0 */
.L_phase2_scale_vec:
    leaq    (%rcx, %rcx, 4), %rbx
    cmpq    %r15, %rbx
    jge     .L_phase2_scale_vec_done

    vmovupd (%rbp, %rcx, 8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_phase2_scale_vec
.L_phase2_scale_vec_done:

    /* Scalar remainder for beta scaling */
    movq    %rcx, %rbx
.L_phase2_scale_scalar:
    cmpq    %r15, %rbx
    jge     .L_phase2_scale_scalar_done
    vmovsd  (%rbp, %rbx, 8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp, %rbx, 8)
    incq    %rbx
    jmp     .L_phase2_scale_scalar
.L_phase2_scale_scalar_done:

    /* Address of tmp[i][0] */
    movq    %rdi, %rax
    xorq    %rdx, %rdx
    divq    %r15                /* rax = i */
    imulq   %r13, %rax          /* rax = i * nj */
    leaq    (%r8, %rax, 8), %rsi  /* rsi = &tmp[i][0] */

    xorq    %rcx, %rcx            /* k = 0 */
.L_phase2_k_loop:
    cmpq    %r13, %rcx
    jge     .L_phase2_k_done

    /* Broadcast tmp[i][k] */
    vmovsd  (%rsi, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = [tik, tik, tik, tik] */

    /* Address of C[k][0] */
    imulq   %r15, %rcx            /* rcx = k * nl */
    leaq    (%r11, %rcx, 8), %rdx  /* rdx = &C[k][0] */

    /* Vector loop over j (step 4) */
    xorq    %rax, %rax            /* j = 0 */
.L_phase2_j_vec:
    leaq    (%rax, %rax, 4), %rbx
    cmpq    %r15, %rbx
    jge     .L_phase2_j_vec_done

    vmovupd (%rdx, %rax, 8), %ymm1    /* C[k][j:j+3] */
    vmovupd (%rbp, %rax, 8), %ymm2    /* D[i][j:j+3] */
    vfmadd231pd %ymm1, %ymm0, %ymm2   /* D += tik * C */
    vmovupd %ymm2, (%rbp, %rax, 8)

    addq    $4, %rax
    jmp     .L_phase2_j_vec
.L_phase2_j_vec_done:

    /* Scalar remainder for j */
    movq    %rax, %rbx
.L_phase2_j_scalar:
    cmpq    %r15, %rbx
    jge     .L_phase2_j_scalar_done

    vmovsd  (%rdx, %rbx, 8), %xmm1    /* C[k][j] */
    vmovsd  (%rbp, %rbx, 8), %xmm2    /* D[i][j] */
    vfmadd231sd %xmm1, %xmm0, %xmm2   /* D += tik * C[k][j] */
    vmovsd  %xmm2, (%rbp, %rbx, 8)

    incq    %rbx
    jmp     .L_phase2_j_scalar
.L_phase2_j_scalar_done:

    /* Next k */
    incq    %rcx
    jmp     .L_phase2_k_loop
.L_phase2_k_done:

    /* Next i */
    movq    %rdi, %rax
    xorq    %rdx, %rdx
    divq    %r15                /* rax = i */
    incq    %rax
    movq    %rax, %rdi
    jmp     .L_phase2_i_loop
.L_phase2_done:

    /* ------------------------------------------------------------ *
     * Epilogue                                                       *
     * ------------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
