.section .text
.globl mm3
.type mm3, @function
mm3:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers, spill E pointer
     * ---------------------------------------------------------- */
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8                  // slot for saved E pointer
    mov     [rsp], r9               // save E (6th argument)

    /* Size parameters → callee-saved registers */
    mov     r12, rdi                // ni
    mov     r13, rsi                // nj
    mov     r14, rdx                // nk
    mov     r15, rcx                // nl
    mov     rbx, r8                 // nm

    /* Stack arguments (after 5 pushes + 8 bytes = 48 bytes adjustment):
     *   [rsp+56] = A, [rsp+64] = B, [rsp+72] = F,
     *   [rsp+80] = C, [rsp+88] = D, [rsp+96] = G
     */

    /* ============================================================
     * Multiplication 1: E = A * B
     *   rows = ni (r12), cols = nj (r13), inner = nk (r14)
     *   E_ptr = [rsp], A_ptr = [rsp+56], B_ptr = [rsp+64]
     * ============================================================ */
    /* Strides and vector limit */
    mov     rax, r13                // nj
    shl     rax, 3                  // nj * 8
    mov     r9, rax                 // r9 = nj_stride (output/right column stride)
    mov     rax, r14                // nk
    shl     rax, 3                  // nk * 8
    mov     rdi, rax                // rdi = nk_stride (left column stride)
    mov     r15, r13                // vec_nj = nj & -4 (r15 free in this mult)
    and     r15, -4

    xor     rax, rax                // i = 0
.L1_i_loop:
    cmp     rax, r12                // i < ni ?
    jge     .L1_i_done

    /* Reload base pointers for this row */
    mov     r10, [rsp]              // E_ptr
    mov     r11, [rsp+56]           // A_ptr
    mov     r8,  [rsp+64]           // B_ptr

    /* Compute row bases: overwrite base pointers with row pointers */
    imul    rdx, rax, r9            // i * nj_stride
    add     r10, rdx                // r10 = E_row
    imul    rdx, rax, rdi           // i * nk_stride
    add     r11, rdx                // r11 = A_row

    /* Zero E_row (vector + scalar) */
    vxorpd  ymm0, ymm0, ymm0
    xor     rdx, rdx                // j = 0
.L1_zero_vec:
    cmp     rdx, r15                // j < vec_nj ?
    jge     .L1_zero_scalar
    vmovupd [r10 + rdx*8], ymm0
    add     rdx, 4
    jmp     .L1_zero_vec
.L1_zero_scalar:
    cmp     rdx, r13                // j < nj ?
    jge     .L1_zero_done
    vmovupd [r10 + rdx*8], xmm0
    inc     rdx
    jmp     .L1_zero_scalar
.L1_zero_done:

    /* Middle loop over k */
    xor     rcx, rcx                // k = 0
.L1_k_loop:
    cmp     rcx, r14                // k < nk ?
    jge     .L1_k_done

    /* Broadcast A[i][k] */
    vbroadcastsd ymm0, [r11 + rcx*8]

    /* Right row base: B_row = B_ptr + k * nj_stride */
    imul    rdx, rcx, r9            // k * nj_stride
    add     rdx, r8                 // rdx = B_row (reuse rdx, was j)

    /* Inner loop over j (vector) */
    xor     rsi, rsi                // j = 0 (rsi free, vec_nj in r15)
.L1_j_vec:
    cmp     rsi, r15                // j < vec_nj ?
    jge     .L1_j_scalar
    vmovupd ymm1, [rdx + rsi*8]     // load B[k][j:j+3]
    vmovupd ymm2, [r10 + rsi*8]     // load E[i][j:j+3]
    vmulpd  ymm1, ymm1, ymm0        // B * A_ik
    vaddpd  ymm2, ymm2, ymm1        // E +=
    vmovupd [r10 + rsi*8], ymm2     // store E
    add     rsi, 4
    jmp     .L1_j_vec

.L1_j_scalar:
    cmp     rsi, r13                // j < nj ?
    jge     .L1_j_done
    movsd   xmm1, [rdx + rsi*8]     // B[k][j]
    mulsd   xmm1, xmm0              // * A[i][k]
    movsd   xmm2, [r10 + rsi*8]     // E[i][j]
    addsd   xmm2, xmm1
    movsd   [r10 + rsi*8], xmm2
    inc     rsi
    jmp     .L1_j_scalar

.L1_j_done:
    inc     rcx
    jmp     .L1_k_loop

.L1_k_done:
    inc     rax
    jmp     .L1_i_loop

.L1_i_done:

    /* ============================================================
     * Multiplication 2: F = C * D
     *   rows = nj (r13), cols = nl (r15), inner = nm (rbx)
     *   F_ptr = [rsp+72], C_ptr = [rsp+80], D_ptr = [rsp+88]
     * ============================================================ */
    /* Strides and vector limit */
    mov     rax, r15                // nl
    shl     rax, 3                  // nl * 8
    mov     r9, rax                 // r9 = nl_stride
    mov     rax, rbx                // nm
    shl     rax, 3                  // nm * 8
    mov     rdi, rax                // rdi = nm_stride
    mov     r12, r15                // vec_nl = nl & -4 (r12 free in this mult)
    and     r12, -4

    xor     rax, rax                // i = 0
.L2_i_loop:
    cmp     rax, r13                // i < nj ?
    jge     .L2_i_done

    /* Reload base pointers */
    mov     r10, [rsp+72]           // F_ptr
    mov     r11, [rsp+80]           // C_ptr
    mov     r8,  [rsp+88]           // D_ptr

    /* Row bases */
    imul    rdx, rax, r9            // i * nl_stride
    add     r10, rdx                // r10 = F_row
    imul    rdx, rax, rdi           // i * nm_stride
    add     r11, rdx                // r11 = C_row

    /* Zero F_row */
    vxorpd  ymm0, ymm0, ymm0
    xor     rdx, rdx                // j = 0
.L2_zero_vec:
    cmp     rdx, r12                // j < vec_nl ?
    jge     .L2_zero_scalar
    vmovupd [r10 + rdx*8], ymm0
    add     rdx, 4
    jmp     .L2_zero_vec
.L2_zero_scalar:
    cmp     rdx, r15                // j < nl ?
    jge     .L2_zero_done
    vmovupd [r10 + rdx*8], xmm0
    inc     rdx
    jmp     .L2_zero_scalar
.L2_zero_done:

    /* Middle loop over k */
    xor     rcx, rcx                // k = 0
.L2_k_loop:
    cmp     rcx, rbx                // k < nm ?
    jge     .L2_k_done

    vbroadcastsd ymm0, [r11 + rcx*8]

    /* D_row = D_ptr + k * nl_stride */
    imul    rdx, rcx, r9
    add     rdx, r8                 // rdx = D_row

    /* Inner loop over j */
    xor     rsi, rsi                // j = 0
.L2_j_vec:
    cmp     rsi, r12                // j < vec_nl ?
    jge     .L2_j_scalar
    vmovupd ymm1, [rdx + rsi*8]
    vmovupd ymm2, [r10 + rsi*8]
    vmulpd  ymm1, ymm1, ymm0
    vaddpd  ymm2, ymm2, ymm1
    vmovupd [r10 + rsi*8], ymm2
    add     rsi, 4
    jmp     .L2_j_vec

.L2_j_scalar:
    cmp     rsi, r15                // j < nl ?
    jge     .L2_j_done
    movsd   xmm1, [rdx + rsi*8]
    mulsd   xmm1, xmm0
    movsd   xmm2, [r10 + rsi*8]
    addsd   xmm2, xmm1
    movsd   [r10 + rsi*8], xmm2
    inc     rsi
    jmp     .L2_j_scalar

.L2_j_done:
    inc     rcx
    jmp     .L2_k_loop

.L2_k_done:
    inc     rax
    jmp     .L2_i_loop

.L2_i_done:

    /* ============================================================
     * Multiplication 3: G = E * F
     *   rows = ni (r12), cols = nl (r15), inner = nj (r13)
     *   G_ptr = [rsp+96], E_ptr = [rsp], F_ptr = [rsp+72]
     * ============================================================ */
    /* Strides and vector limit (reuse nl_stride from mult2, nj_stride from mult1) */
    mov     rax, r15                // nl
    shl     rax, 3
    mov     r9, rax                 // r9 = nl_stride
    mov     rax, r13                // nj
    shl     rax, 3
    mov     rdi, rax                // rdi = nj_stride
    mov     r14, r15                // vec_nl = nl & -4 (r14 free in this mult)
    and     r14, -4

    xor     rax, rax                // i = 0
.L3_i_loop:
    cmp     rax, r12                // i < ni ?
    jge     .L3_i_done

    /* Reload base pointers */
    mov     r10, [rsp+96]           // G_ptr
    mov     r11, [rsp]              // E_ptr
    mov     r8,  [rsp+72]           // F_ptr

    /* Row bases */
    imul    rdx, rax, r9            // i * nl_stride
    add     r10, rdx                // r10 = G_row
    imul    rdx, rax, rdi           // i * nj_stride
    add     r11, rdx                // r11 = E_row

    /* Zero G_row */
    vxorpd  ymm0, ymm0, ymm0
    xor     rdx, rdx                // j = 0
.L3_zero_vec:
    cmp     rdx, r14                // j < vec_nl ?
    jge     .L3_zero_scalar
    vmovupd [r10 + rdx*8], ymm0
    add     rdx, 4
    jmp     .L3_zero_vec
.L3_zero_scalar:
    cmp     rdx, r15                // j < nl ?
    jge     .L3_zero_done
    vmovupd [r10 + rdx*8], xmm0
    inc     rdx
    jmp     .L3_zero_scalar
.L3_zero_done:

    /* Middle loop over k */
    xor     rcx, rcx                // k = 0
.L3_k_loop:
    cmp     rcx, r13                // k < nj ?
    jge     .L3_k_done

    vbroadcastsd ymm0, [r11 + rcx*8]

    /* F_row = F_ptr + k * nl_stride */
    imul    rdx, rcx, r9
    add     rdx, r8                 // rdx = F_row

    /* Inner loop over j */
    xor     rsi, rsi                // j = 0
.L3_j_vec:
    cmp     rsi, r14                // j < vec_nl ?
    jge     .L3_j_scalar
    vmovupd ymm1, [rdx + rsi*8]
    vmovupd ymm2, [r10 + rsi*8]
    vmulpd  ymm1, ymm1, ymm0
    vaddpd  ymm2, ymm2, ymm1
    vmovupd [r10 + rsi*8], ymm2
    add     rsi, 4
    jmp     .L3_j_vec

.L3_j_scalar:
    cmp     rsi, r15                // j < nl ?
    jge     .L3_j_done
    movsd   xmm1, [rdx + rsi*8]
    mulsd   xmm1, xmm0
    movsd   xmm2, [r10 + rsi*8]
    addsd   xmm2, xmm1
    movsd   [r10 + rsi*8], xmm2
    inc     rsi
    jmp     .L3_j_scalar

.L3_j_done:
    inc     rcx
    jmp     .L3_k_loop

.L3_k_done:
    inc     rax
    jmp     .L3_i_loop

.L3_i_done:

    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    vzeroupper
    add     rsp, 8                  // discard saved E slot
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.size mm3, .-mm3
