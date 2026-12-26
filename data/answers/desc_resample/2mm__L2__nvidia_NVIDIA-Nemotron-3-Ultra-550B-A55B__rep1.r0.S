.text
.globl mm2

mm2:
    /* ------------------------------------------------------------
     * Register assignment (System V AMD64 calling convention):
     *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
     *   xmm0 = alpha, xmm1 = beta
     *   r8  = tmp, r9 = A
     *   Stack: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
     * ------------------------------------------------------------
     * Callee-saved registers we use: rbx, rbp, r12-r15.
     * We also temporarily save r11 (C base) on the stack.
     * ------------------------------------------------------------ */

    /* Move integer/pointer arguments to callee-saved registers */
    mov     r12, rdi            /* ni */
    mov     r13, rsi            /* nj */
    mov     r14, rdx            /* nk */
    mov     r15, rcx            /* nl */
    mov     rbx, r8             /* tmp */
    mov     rbp, r9             /* A */

    /* Load stack arguments (B, C, D) */
    mov     r10, [rsp+8]        /* B */
    mov     r11, [rsp+16]       /* C */
    mov     r8,  [rsp+24]       /* D */

    /* Save callee-saved registers */
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    /* Save C base (r11) for Phase 2 */
    push    r11

    /* Broadcast alpha, beta; create zero vector */
    vmovapd xmm3, xmm0          /* save alpha in xmm3 */
    vbroadcastsd ymm2, xmm0     /* alpha in ymm2 */
    vbroadcastsd ymm3, xmm1     /* beta  in ymm3 */
    vxorpd  ymm0, ymm0, ymm0    /* zero vector */

    /* ============================================================
     * Phase 1: tmp = alpha * A * B
     *   A: ni x nk (row-major, base rbp)
     *   B: nk x nj (row-major, base r10)
     *   tmp: ni x nj (row-major, base rbx)
     * ============================================================ */

    /* Row pointers for A and tmp */
    mov     r9, rbp             /* A_row = A_base */
    mov     rax, rbx            /* tmp_row = tmp_base */
    xor     rcx, rcx            /* i = 0 */

.L_i_loop_1:
    cmp     rcx, r12
    jge     .L_i_loop_1_end

    /* nj_vec = nj & -4 (multiple of 4) */
    mov     r11, r13
    and     r11, -4

    /* Zero tmp_row[0..nj-1] */
    xor     rsi, rsi
.L_zero_vec:
    cmp     rsi, r11
    jge     .L_zero_vec_done
    vmovupd [rax + rsi*8], ymm0
    add     rsi, 4
    jmp     .L_zero_vec
.L_zero_vec_done:
    cmp     rsi, r13
    jge     .L_zero_done
.L_zero_rem:
    vmovsd  [rax + rsi*8], xmm0
    inc     rsi
    cmp     rsi, r13
    jl      .L_zero_rem
.L_zero_done:

    /* B_row = B_base, k = 0 */
    mov     rdi, r10
    xor     rdx, rdx

.L_k_loop_1:
    cmp     rdx, r14
    jge     .L_k_loop_1_end

    /* a = alpha * A[A_row + k*8] */
    vmovsd  xmm4, [r9 + rdx*8]
    mulsd   xmm4, xmm3
    vbroadcastsd ymm4, xmm4

    /* Vector loop over j (step 4) */
    xor     rsi, rsi
.L_j_vec_loop_1:
    cmp     rsi, r11
    jge     .L_j_vec_loop_1_done
    vmovupd ymm5, [rdi + rsi*8]          /* load B */
    vmovupd ymm6, [rax + rsi*8]          /* load tmp */
    vmulpd  ymm7, ymm4, ymm5             /* ymm7 = a * B */
    vaddpd  ymm6, ymm6, ymm7             /* tmp += a*B */
    vmovupd [rax + rsi*8], ymm6          /* store tmp */
    add     rsi, 4
    jmp     .L_j_vec_loop_1
.L_j_vec_loop_1_done:

    /* Remainder loop over j */
    cmp     rsi, r13
    jge     .L_j_rem_loop_1_done
.L_j_rem_loop_1:
    movsd   xmm5, [rdi + rsi*8]
    mulsd   xmm5, xmm4
    addsd   xmm5, [rax + rsi*8]
    movsd   [rax + rsi*8], xmm5
    inc     rsi
    cmp     rsi, r13
    jl      .L_j_rem_loop_1
.L_j_rem_loop_1_done:

    /* B_row += nj*8 */
    lea     rdi, [rdi + r13*8]
    inc     rdx
    jmp     .L_k_loop_1
.L_k_loop_1_end:

    /* Advance A_row and tmp_row */
    lea     r9, [r9 + r14*8]       /* A_row += nk*8 */
    lea     rax, [rax + r13*8]     /* tmp_row += nj*8 */
    inc     rcx
    jmp     .L_i_loop_1
.L_i_loop_1_end:

    /* Restore C base */
    pop     r11

    /* ============================================================
     * Phase 2: D = beta * D + tmp * C
     *   tmp: ni x nj (base rbx)
     *   C:   nj x nl (base r11)
     *   D:   ni x nl (base r8)   (input and output)
     * ============================================================ */

    /* nl_vec = nl & -4 */
    mov     r10, r15
    and     r10, -4

    /* Row pointers for D and tmp */
    mov     r9, r8              /* D_row = D_base */
    mov     rax, rbx            /* tmp_row = tmp_base */
    xor     rcx, rcx            /* i = 0 */

.L_i_loop_2:
    cmp     rcx, r12
    jge     .L_i_loop_2_end

    /* Scale D_row by beta */
    xor     rsi, rsi
.L_scale_vec:
    cmp     rsi, r10
    jge     .L_scale_vec_done
    vmovupd ymm6, [r9 + rsi*8]
    vmulpd  ymm6, ymm6, ymm3
    vmovupd [r9 + rsi*8], ymm6
    add     rsi, 4
    jmp     .L_scale_vec
.L_scale_vec_done:
    cmp     rsi, r15
    jge     .L_scale_done
.L_scale_rem:
    movsd   xmm6, [r9 + rsi*8]
    mulsd   xmm6, xmm1
    movsd   [r9 + rsi*8], xmm6
    inc     rsi
    cmp     rsi, r15
    jl      .L_scale_rem
.L_scale_done:

    /* C_row = C_base, k = 0 */
    mov     rdi, r11
    xor     rdx, rdx

.L_k_loop_2:
    cmp     rdx, r13
    jge     .L_k_loop_2_end

    /* t = tmp[tmp_row + k*8] */
    vmovsd  xmm4, [rax + rdx*8]
    vbroadcastsd ymm4, xmm4

    /* Vector loop over l (step 4) */
    xor     rsi, rsi
.L_l_vec_loop_2:
    cmp     rsi, r10
    jge     .L_l_vec_loop_2_done
    vmovupd ymm5, [rdi + rsi*8]          /* load C */
    vmovupd ymm6, [r9 + rsi*8]           /* load D */
    vmulpd  ymm7, ymm4, ymm5             /* ymm7 = t * C */
    vaddpd  ymm6, ymm6, ymm7             /* D += t*C */
    vmovupd [r9 + rsi*8], ymm6           /* store D */
    add     rsi, 4
    jmp     .L_l_vec_loop_2
.L_l_vec_loop_2_done:

    /* Remainder loop over l */
    cmp     rsi, r15
    jge     .L_l_rem_loop_2_done
.L_l_rem_loop_2:
    movsd   xmm5, [rdi + rsi*8]
    mulsd   xmm5, xmm4
    addsd   xmm5, [r9 + rsi*8]
    movsd   [r9 + rsi*8], xmm5
    inc     rsi
    cmp     rsi, r15
    jl      .L_l_rem_loop_2
.L_l_rem_loop_2_done:

    /* C_row += nl*8 */
    lea     rdi, [rdi + r15*8]
    inc     rdx
    jmp     .L_k_loop_2
.L_k_loop_2_end:

    /* Advance D_row and tmp_row */
    lea     r9, [r9 + r15*8]       /* D_row += nl*8 */
    lea     rax, [rax + r13*8]     /* tmp_row += nj*8 */
    inc     rcx
    jmp     .L_i_loop_2
.L_i_loop_2_end:

    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ------------------------------------------------------------ */
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
