.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: set up frame pointer and save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack frame relative to %rbp:
     *   16(%rbp) = B
     *   24(%rbp) = C
     *   32(%rbp) = D
     */

    /* Register assignment:
     * rdi = ni
     * rsi = nj
     * rdx = nk
     * rcx = nl -> move to r14
     * r8  = tmp
     * r9  = A
     * r10 = B (from stack)
     * r11 = C (from stack) -> later stride_nk
     * r12 = D (from stack) -> later k counter
     * r13 = stride_nj
     * r14 = nl
     * r15 = tmp_row_ptr
     * rbx = i
     * rbp = B_row_ptr / C_row_ptr
     * rax = A_row_ptr / D_row_ptr
     * r9  = nj_vec (first) / nl_vec (second)
     * r8  = stride_nk (first) / beta broadcast (second)
     */

    movq    %rcx, %r14            /* r14 = nl */

    movq    16(%rbp), %r10        /* r10 = B base */
    movq    24(%rbp), %r11        /* r11 = C base */
    movq    32(%rbp), %r12        /* r12 = D base */

    movq    %rsi, %r13
    shlq    $3, %r13              /* r13 = stride_nj */

    movq    %rdx, %r11            /* r11 = nk */
    shlq    $3, %r11              /* r11 = stride_nk */

    movq    %rsi, %r9
    andq    $-4, %r9              /* r9 = nj_vec */

    movq    %r9, %rax             /* rax = A_row_ptr = A (r9 is A at entry) */
    /* Now r9 free for nj_vec */

    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = alpha */

    vxorpd  %ymm5, %ymm5, %ymm5   /* zero vector */

    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r8, %r15             /* r15 = tmp_row_ptr = tmp */

    /* ============================================================
     * First loop nest: tmp = alpha * A * B
     * ============================================================ */
.L_outer_i_1:
    cmpq    %rdi, %rbx
    jge     .L_outer_i_1_done

    /* Zero tmp row */
    xorq    %rcx, %rcx
.L_zero_vec_1:
    cmpq    %r9, %rcx
    jge     .L_zero_tail_1
    vmovupd %ymm5, (%r15,%rcx,8)
    addq    $4, %rcx
    jmp     .L_zero_vec_1
.L_zero_tail_1:
    cmpq    %rsi, %rcx
    jge     .L_zero_done_1
    vmovsd  %xmm5, (%r15,%rcx,8)
    addq    $1, %rcx
    jmp     .L_zero_tail_1
.L_zero_done_1:

    xorq    %r12, %r12            /* k = 0 */
    movq    %r10, %rbp            /* rbp = B_row_ptr = B */

.L_middle_k_1:
    cmpq    %rdx, %r12
    jge     .L_middle_k_1_done

    vmovsd  (%rax,%r12,8), %xmm2      /* A_ik */
    vmulsd  %xmm0, %xmm2, %xmm2       /* alpha * A_ik */
    vbroadcastsd  %xmm2, %ymm2        /* ymm2 = tmp_val */

    xorq    %rcx, %rcx
.L_inner_j_vec_1:
    cmpq    %r9, %rcx
    jge     .L_inner_j_tail_1
    vmovupd (%r15,%rcx,8), %ymm4
    vmovupd (%rbp,%rcx,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%r15,%rcx,8)
    addq    $4, %rcx
    jmp     .L_inner_j_vec_1

.L_inner_j_tail_1:
    cmpq    %rsi, %rcx
    jge     .L_inner_j_tail_1_done
    vmovsd  (%r15,%rcx,8), %xmm4
    vmovsd  (%rbp,%rcx,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%r15,%rcx,8)
    addq    $1, %rcx
    jmp     .L_inner_j_tail_1
.L_inner_j_tail_1_done:

    addq    $1, %r12
    addq    %r13, %rbp            /* B_row_ptr += stride_nj */
    jmp     .L_middle_k_1

.L_middle_k_1_done:

    addq    $1, %rbx
    addq    %r13, %r15            /* tmp_row_ptr += stride_nj */
    addq    %r11, %rax            /* A_row_ptr += stride_nk */
    jmp     .L_outer_i_1

.L_outer_i_1_done:

    /* ============================================================
     * Second loop nest: D = beta * D + tmp * C
     * ============================================================ */
    /* Compute stride_nl = nl * 8 (nl in r14) */
    movq    %r14, %r11
    shlq    $3, %r11              /* r11 = stride_nl */

    /* nl_vec */
    movq    %r14, %r9
    andq    $-4, %r9              /* r9 = nl_vec */

    /* Reload C and D bases */
    movq    24(%rbp), %r10        /* r10 = C base */
    movq    32(%rbp), %rax        /* rax = D base (will be D_row_ptr) */

    /* Broadcast beta */
    vbroadcastsd  %xmm1, %ymm1    /* ymm1 = beta */

    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r8, %r15             /* r15 = tmp_row_ptr = tmp */

.L_outer_i_2:
    cmpq    %rdi, %rbx
    jge     .L_outer_i_2_done

    /* Scale D row by beta */
    xorq    %rcx, %rcx
.L_scale_vec_2:
    cmpq    %r9, %rcx
    jge     .L_scale_tail_2
    vmovupd (%rax,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rcx,8)
    addq    $4, %rcx
    jmp     .L_scale_vec_2
.L_scale_tail_2:
    cmpq    %r14, %rcx
    jge     .L_scale_done_2
    vmovsd  (%rax,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%rcx,8)
    addq    $1, %rcx
    jmp     .L_scale_tail_2
.L_scale_done_2:

    xorq    %r12, %r12            /* k = 0 */
    movq    %r10, %rbp            /* rbp = C_row_ptr = C */

.L_middle_k_2:
    cmpq    %rsi, %r12
    jge     .L_middle_k_2_done

    vmovsd  (%r15,%r12,8), %xmm2
    vbroadcastsd  %xmm2, %ymm2

    xorq    %rcx, %rcx
.L_inner_j_vec_2:
    cmpq    %r9, %rcx
    jge     .L_inner_j_tail_2
    vmovupd (%rax,%rcx,8), %ymm4
    vmovupd (%rbp,%rcx,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%rax,%rcx,8)
    addq    $4, %rcx
    jmp     .L_inner_j_vec_2

.L_inner_j_tail_2:
    cmpq    %r14, %rcx
    jge     .L_inner_j_tail_2_done
    vmovsd  (%rax,%rcx,8), %xmm4
    vmovsd  (%rbp,%rcx,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%rax,%rcx,8)
    addq    $1, %rcx
    jmp     .L_inner_j_tail_2
.L_inner_j_tail_2_done:

    addq    $1, %r12
    addq    %r11, %rbp            /* C_row_ptr += stride_nl */
    jmp     .L_middle_k_2

.L_middle_k_2_done:

    addq    $1, %rbx
    addq    %r13, %r15            /* tmp_row_ptr += stride_nj */
    addq    %r11, %rax            /* D_row_ptr += stride_nl */
    jmp     .L_outer_i_2

.L_outer_i_2_done:

    /* Clean up AVX state */
    vzeroupper

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
