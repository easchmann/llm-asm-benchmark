.section .text
.globl mm2
.type mm2, @function
mm2:
    /* ============================================================
     * Prologue: save callee-saved registers
     * ============================================================ */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* Stack now aligned (6*8=48 bytes). Arguments on stack:
     *   B: 56(%rsp)
     *   C: 64(%rsp)
     *   D: 72(%rsp) */

    /* ============================================================
     * Load stack arguments and compute constants
     * ============================================================ */
    movq    56(%rsp), %r10        /* r10 = B base */
    movq    64(%rsp), %r11        /* r11 = C base (temporary) */
    movq    72(%rsp), %r12        /* r12 = D base (temporary) */

    /* Strides in bytes */
    movq    %rsi, %r13            /* r13 = nj */
    shlq    $3, %r13              /* r13 = stride_nj = nj*8 */
    movq    %rdx, %r11            /* r11 = nk */
    shlq    $3, %r11              /* r11 = stride_nk = nk*8 */

    /* Vector loop limits (multiples of 4) */
    movq    %rsi, %r14            /* r14 = nj */
    andq    $-4, %r14             /* r14 = nj_vec */

    /* Broadcast alpha to ymm0 (4 doubles) */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = [alpha, alpha, alpha, alpha] */

    /* Zero vector for clearing tmp */
    vxorpd  %ymm5, %ymm5, %ymm5   /* ymm5 = 0 */

    /* Initialize row pointers for first loop */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r8, %r15             /* r15 = tmp_row_ptr = tmp */
    movq    %r9, %rax             /* rax = A_row_ptr = A */

    /* ============================================================
     * First loop nest: tmp = alpha * A * B
     * ============================================================ */
L_outer_i_1:
    cmpq    %rdi, %rbx            /* i < ni? */
    jge     L_outer_i_1_done

    /* Zero tmp row: tmp[i*nj : i*nj+nj-1] = 0 */
    xorq    %rcx, %rcx            /* j = 0 (use rcx as counter) */
L_zero_vec_1:
    cmpq    %r14, %rcx            /* j < nj_vec? */
    jge     L_zero_tail_1
    vmovupd %ymm5, (%r15,%rcx,8)  /* store 4 zeros */
    addq    $4, %rcx
    jmp     L_zero_vec_1
L_zero_tail_1:
    cmpq    %rsi, %rcx            /* j < nj? */
    jge     L_zero_done_1
    vmovsd  %xmm5, (%r15,%rcx,8)  /* store 1 zero (fix: use vmovsd, not vmovupd) */
    addq    $1, %rcx
    jmp     L_zero_tail_1
L_zero_done_1:

    /* Middle loop over k */
    xorq    %r12, %r12            /* k = 0 */
    movq    %r10, %rbp            /* rbp = B_row_ptr = B */

L_middle_k_1:
    cmpq    %rdx, %r12            /* k < nk? (rdx = nk preserved) */
    jge     L_middle_k_1_done

    /* Load A[i*nk + k] and compute tmp_val = alpha * A_ik */
    vmovsd  (%rax,%r12,8), %xmm2      /* xmm2 = A_ik */
    vmulsd  %xmm0, %xmm2, %xmm2       /* xmm2 = alpha * A_ik */
    vbroadcastsd  %xmm2, %ymm2        /* ymm2 = [tmp_val, tmp_val, tmp_val, tmp_val] */

    /* Inner loop j vectorized */
    xorq    %rcx, %rcx            /* j = 0 */
L_inner_j_vec_1:
    cmpq    %r14, %rcx            /* j < nj_vec? */
    jge     L_inner_j_tail_1
    vmovupd (%r15,%rcx,8), %ymm4      /* load tmp[j:j+3] */
    vmovupd (%rbp,%rcx,8), %ymm3      /* load B[k*nj + j : j+3] */
    vfmadd231pd %ymm2, %ymm3, %ymm4   /* ymm4 = tmp_val * B + tmp */
    vmovupd %ymm4, (%r15,%rcx,8)      /* store back */
    addq    $4, %rcx
    jmp     L_inner_j_vec_1

L_inner_j_tail_1:
    cmpq    %rsi, %rcx            /* j < nj? */
    jge     L_inner_j_tail_1_done
    /* Scalar: tmp[j] += tmp_val * B[k*nj + j] */
    vmovsd  (%r15,%rcx,8), %xmm4      /* load tmp[j] */
    vmovsd  (%rbp,%rcx,8), %xmm3      /* load B[j] */
    vfmadd231sd %xmm2, %xmm3, %xmm4   /* xmm4 = tmp_val * B + tmp */
    vmovsd  %xmm4, (%r15,%rcx,8)      /* store tmp[j] */
    addq    $1, %rcx
    jmp     L_inner_j_tail_1
L_inner_j_tail_1_done:

    /* Next k */
    addq    $1, %r12
    addq    %r13, %rbp            /* B_row_ptr += stride_nj */
    jmp     L_middle_k_1

L_middle_k_1_done:

    /* Next i */
    addq    $1, %rbx
    addq    %r13, %r15            /* tmp_row_ptr += stride_nj */
    addq    %r11, %rax            /* A_row_ptr += stride_nk */
    jmp     L_outer_i_1

L_outer_i_1_done:

    /* ============================================================
     * Second loop nest: D = beta * D + tmp * C
     * ============================================================ */

    /* Reload C base from stack */
    movq    64(%rsp), %r11        /* r11 = C base */
    /* Reload D base from stack */
    movq    72(%rsp), %rax        /* rax = D base (will be D_row_ptr) */

    /* Compute stride_nl = nl * 8 */
    movq    %rcx, %r14            /* rcx = nl */
    shlq    $3, %r14              /* r14 = stride_nl */

    /* Vector limit for nl */
    movq    %rcx, %r10            /* r10 = nl */
    andq    $-4, %r10             /* r10 = nl_vec */

    /* Save nl in rdx for tail loop limit (nk no longer needed) */
    movq    %rcx, %rdx            /* rdx = nl */

    /* Broadcast beta to ymm1 */
    vbroadcastsd  %xmm1, %ymm1    /* ymm1 = [beta, beta, beta, beta] */

    /* Outer loop i */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r8, %r15             /* r15 = tmp_row_ptr = tmp */

L_outer_i_2:
    cmpq    %rdi, %rbx            /* i < ni? */
    jge     L_outer_i_2_done

    /* Scale D row by beta: D[i*nl : i*nl+nl-1] *= beta */
    xorq    %rcx, %rcx            /* j = 0 */
L_scale_vec_2:
    cmpq    %r10, %rcx            /* j < nl_vec? */
    jge     L_scale_tail_2
    vmovupd (%rax,%rcx,8), %ymm2      /* load D[j:j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2       /* ymm2 *= beta */
    vmovupd %ymm2, (%rax,%rcx,8)      /* store back */
    addq    $4, %rcx
    jmp     L_scale_vec_2
L_scale_tail_2:
    cmpq    %rdx, %rcx            /* j < nl? */
    jge     L_scale_done_2
    vmovsd  (%rax,%rcx,8), %xmm2      /* load D[j] */
    vmulsd  %xmm1, %xmm2, %xmm2       /* xmm2 *= beta */
    vmovsd  %xmm2, (%rax,%rcx,8)      /* store back */
    addq    $1, %rcx
    jmp     L_scale_tail_2
L_scale_done_2:

    /* Middle loop k = 0..nj-1 */
    xorq    %r12, %r12            /* k = 0 */
    movq    %r11, %rbp            /* rbp = C_row_ptr = C */

L_middle_k_2:
    cmpq    %rsi, %r12            /* k < nj? */
    jge     L_middle_k_2_done

    /* Load tmp[i*nj + k] */
    vmovsd  (%r15,%r12,8), %xmm2      /* xmm2 = tmp_val */
    vbroadcastsd  %xmm2, %ymm2        /* ymm2 = [tmp_val, tmp_val, tmp_val, tmp_val] */

    /* Inner loop j vectorized */
    xorq    %rcx, %rcx            /* j = 0 */
L_inner_j_vec_2:
    cmpq    %r10, %rcx            /* j < nl_vec? */
    jge     L_inner_j_tail_2
    vmovupd (%rax,%rcx,8), %ymm4      /* load D[j:j+3] */
    vmovupd (%rbp,%rcx,8), %ymm3      /* load C[k*nl + j : j+3] */
    vfmadd231pd %ymm2, %ymm3, %ymm4   /* ymm4 = tmp_val * C + D */
    vmovupd %ymm4, (%rax,%rcx,8)      /* store D[j:j+3] */
    addq    $4, %rcx
    jmp     L_inner_j_vec_2

L_inner_j_tail_2:
    cmpq    %rdx, %rcx            /* j < nl? */
    jge     L_inner_j_tail_2_done
    /* Scalar: D[j] += tmp_val * C[k*nl + j] */
    vmovsd  (%rax,%rcx,8), %xmm4      /* load D[j] */
    vmovsd  (%rbp,%rcx,8), %xmm3      /* load C[j] */
    vfmadd231sd %xmm2, %xmm3, %xmm4   /* xmm4 = tmp_val * C + D */
    vmovsd  %xmm4, (%rax,%rcx,8)      /* store D[j] */
    addq    $1, %rcx
    jmp     L_inner_j_tail_2
L_inner_j_tail_2_done:

    /* Next k */
    addq    $1, %r12
    addq    %r14, %rbp            /* C_row_ptr += stride_nl */
    jmp     L_middle_k_2

L_middle_k_2_done:

    /* Next i */
    addq    $1, %rbx
    addq    %r13, %r15            /* tmp_row_ptr += stride_nj */
    addq    %r14, %rax            /* D_row_ptr += stride_nl */
    jmp     L_outer_i_2

L_outer_i_2_done:

    /* ============================================================
     * Epilogue
     * ============================================================ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
