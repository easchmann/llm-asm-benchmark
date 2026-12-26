.section .text
.globl mm3
.type mm3, @function
mm3:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers, spill E pointer
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                  # slot for saved E pointer
    movq    %r9, (%rsp)               # save E (6th argument)

    /* Size parameters -> callee-saved registers */
    movq    %rdi, %r12                # ni
    movq    %rsi, %r13                # nj
    movq    %rdx, %r14                # nk
    movq    %rcx, %r15                # nl
    movq    %r8,  %rbx                # nm

    /* Stack arguments (after 5 pushes + 8 bytes = 48 bytes adjustment):
     *   (%rsp+56) = A, (%rsp+64) = B, (%rsp+72) = F,
     *   (%rsp+80) = C, (%rsp+88) = D, (%rsp+96) = G
     */

    /* ============================================================
     * Multiplication 1: E = A * B
     *   rows = ni (%r12), cols = nj (%r13), inner = nk (%r14)
     *   E_ptr = (%rsp), A_ptr = (%rsp+56), B_ptr = (%rsp+64)
     * ============================================================ */
    /* Strides and vector limit */
    movq    %r13, %rax                # nj
    shlq    $3, %rax                  # nj * 8
    movq    %rax, %r9                 # %r9 = nj_stride (output/right column stride)
    movq    %r14, %rax                # nk
    shlq    $3, %rax                  # nk * 8
    movq    %rax, %rdi                # %rdi = nk_stride (left column stride)
    movq    %r13, %r15                # vec_nj = nj & -4 (%r15 free in this mult)
    andq    $-4, %r15

    xorq    %rax, %rax                # i = 0
.L1_i_loop:
    cmpq    %r12, %rax                # i < ni ?
    jge     .L1_i_done

    /* Reload base pointers for this row */
    movq    (%rsp), %r10              # E_ptr
    movq    56(%rsp), %r11            # A_ptr
    movq    64(%rsp), %r8             # B_ptr

    /* Compute row bases: overwrite base pointers with row pointers */
    imulq   %r9, %rax, %rdx           # i * nj_stride
    addq    %rdx, %r10                # %r10 = E_row
    imulq   %rdi, %rax, %rdx          # i * nk_stride
    addq    %rdx, %r11                # %r11 = A_row

    /* Zero E_row (vector + scalar) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx                # j = 0
.L1_zero_vec:
    cmpq    %r15, %rdx                # j < vec_nj ?
    jge     .L1_zero_scalar
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    jmp     .L1_zero_vec
.L1_zero_scalar:
    cmpq    %r13, %rdx                # j < nj ?
    jge     .L1_zero_done
    vmovupd %xmm0, (%r10,%rdx,8)
    incq    %rdx
    jmp     .L1_zero_scalar
.L1_zero_done:

    /* Middle loop over k */
    xorq    %rcx, %rcx                # k = 0
.L1_k_loop:
    cmpq    %r14, %rcx                # k < nk ?
    jge     .L1_k_done

    /* Broadcast A[i][k] */
    vbroadcastsd (%r11,%rcx,8), %ymm0

    /* Right row base: B_row = B_ptr + k * nj_stride */
    imulq   %r9, %rcx, %rdx           # k * nj_stride
    addq    %r8, %rdx                 # %rdx = B_row (reuse %rdx, was j)

    /* Inner loop over j (vector) */
    xorq    %rsi, %rsi                # j = 0 (%rsi free, vec_nj in %r15)
.L1_j_vec:
    cmpq    %r15, %rsi                # j < vec_nj ?
    jge     .L1_j_scalar
    vmovupd (%rdx,%rsi,8), %ymm1      # load B[k][j:j+3]
    vmovupd (%r10,%rsi,8), %ymm2      # load E[i][j:j+3]
    vmulpd  %ymm0, %ymm1, %ymm1       # B * A_ik
    vaddpd  %ymm1, %ymm2, %ymm2       # E +=
    vmovupd %ymm2, (%r10,%rsi,8)      # store E
    addq    $4, %rsi
    jmp     .L1_j_vec

.L1_j_scalar:
    cmpq    %r13, %rsi                # j < nj ?
    jge     .L1_j_done
    movsd   (%rdx,%rsi,8), %xmm1      # B[k][j]
    mulsd   %xmm0, %xmm1              # * A[i][k]
    movsd   (%r10,%rsi,8), %xmm2      # E[i][j]
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10,%rsi,8)
    incq    %rsi
    jmp     .L1_j_scalar

.L1_j_done:
    incq    %rcx
    jmp     .L1_k_loop

.L1_k_done:
    incq    %rax
    jmp     .L1_i_loop

.L1_i_done:

    /* ============================================================
     * Multiplication 2: F = C * D
     *   rows = nj (%r13), cols = nl (%r15), inner = nm (%rbx)
     *   F_ptr = (%rsp+72), C_ptr = (%rsp+80), D_ptr = (%rsp+88)
     * ============================================================ */
    /* Strides and vector limit */
    movq    %r15, %rax                # nl
    shlq    $3, %rax                  # nl * 8
    movq    %rax, %r9                 # %r9 = nl_stride
    movq    %rbx, %rax                # nm
    shlq    $3, %rax                  # nm * 8
    movq    %rax, %rdi                # %rdi = nm_stride
    movq    %r15, %r12                # vec_nl = nl & -4 (%r12 free in this mult)
    andq    $-4, %r12

    xorq    %rax, %rax                # i = 0
.L2_i_loop:
    cmpq    %r13, %rax                # i < nj ?
    jge     .L2_i_done

    /* Reload base pointers */
    movq    72(%rsp), %r10            # F_ptr
    movq    80(%rsp), %r11            # C_ptr
    movq    88(%rsp), %r8             # D_ptr

    /* Row bases */
    imulq   %r9, %rax, %rdx           # i * nl_stride
    addq    %rdx, %r10                # %r10 = F_row
    imulq   %rdi, %rax, %rdx          # i * nm_stride
    addq    %rdx, %r11                # %r11 = C_row

    /* Zero F_row */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx                # j = 0
.L2_zero_vec:
    cmpq    %r12, %rdx                # j < vec_nl ?
    jge     .L2_zero_scalar
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    jmp     .L2_zero_vec
.L2_zero_scalar:
    cmpq    %r15, %rdx                # j < nl ?
    jge     .L2_zero_done
    vmovupd %xmm0, (%r10,%rdx,8)
    incq    %rdx
    jmp     .L2_zero_scalar
.L2_zero_done:

    /* Middle loop over k */
    xorq    %rcx, %rcx                # k = 0
.L2_k_loop:
    cmpq    %rbx, %rcx                # k < nm ?
    jge     .L2_k_done

    vbroadcastsd (%r11,%rcx,8), %ymm0

    /* D_row = D_ptr + k * nl_stride */
    imulq   %r9, %rcx, %rdx
    addq    %r8, %rdx                 # %rdx = D_row

    /* Inner loop over j */
    xorq    %rsi, %rsi                # j = 0
.L2_j_vec:
    cmpq    %r12, %rsi                # j < vec_nl ?
    jge     .L2_j_scalar
    vmovupd (%rdx,%rsi,8), %ymm1
    vmovupd (%r10,%rsi,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rsi,8)
    addq    $4, %rsi
    jmp     .L2_j_vec

.L2_j_scalar:
    cmpq    %r15, %rsi                # j < nl ?
    jge     .L2_j_done
    movsd   (%rdx,%rsi,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r10,%rsi,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10,%rsi,8)
    incq    %rsi
    jmp     .L2_j_scalar

.L2_j_done:
    incq    %rcx
    jmp     .L2_k_loop

.L2_k_done:
    incq    %rax
    jmp     .L2_i_loop

.L2_i_done:

    /* ============================================================
     * Multiplication 3: G = E * F
     *   rows = ni (%r12), cols = nl (%r15), inner = nj (%r13)
     *   G_ptr = (%rsp+96), E_ptr = (%rsp), F_ptr = (%rsp+72)
     * ============================================================ */
    /* Strides and vector limit (reuse nl_stride from mult2, nj_stride from mult1) */
    movq    %r15, %rax                # nl
    shlq    $3, %rax
    movq    %rax, %r9                 # %r9 = nl_stride
    movq    %r13, %rax                # nj
    shlq    $3, %rax
    movq    %rax, %rdi                # %rdi = nj_stride
    movq    %r15, %r14                # vec_nl = nl & -4 (%r14 free in this mult)
    andq    $-4, %r14

    xorq    %rax, %rax                # i = 0
.L3_i_loop:
    cmpq    %r12, %rax                # i < ni ?
    jge     .L3_i_done

    /* Reload base pointers */
    movq    96(%rsp), %r10            # G_ptr
    movq    (%rsp), %r11              # E_ptr
    movq    72(%rsp), %r8             # F_ptr

    /* Row bases */
    imulq   %r9, %rax, %rdx           # i * nl_stride
    addq    %rdx, %r10                # %r10 = G_row
    imulq   %rdi, %rax, %rdx          # i * nj_stride
    addq    %rdx, %r11                # %r11 = E_row

    /* Zero G_row */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx                # j = 0
.L3_zero_vec:
    cmpq    %r14, %rdx                # j < vec_nl ?
    jge     .L3_zero_scalar
    vmovupd %ymm0, (%r10,%rdx,8)
    addq    $4, %rdx
    jmp     .L3_zero_vec
.L3_zero_scalar:
    cmpq    %r15, %rdx                # j < nl ?
    jge     .L3_zero_done
    vmovupd %xmm0, (%r10,%rdx,8)
    incq    %rdx
    jmp     .L3_zero_scalar
.L3_zero_done:

    /* Middle loop over k */
    xorq    %rcx, %rcx                # k = 0
.L3_k_loop:
    cmpq    %r13, %rcx                # k < nj ?
    jge     .L3_k_done

    vbroadcastsd (%r11,%rcx,8), %ymm0

    /* F_row = F_ptr + k * nl_stride */
    imulq   %r9, %rcx, %rdx
    addq    %r8, %rdx                 # %rdx = F_row

    /* Inner loop over j */
    xorq    %rsi, %rsi                # j = 0
.L3_j_vec:
    cmpq    %r14, %rsi                # j < vec_nl ?
    jge     .L3_j_scalar
    vmovupd (%rdx,%rsi,8), %ymm1
    vmovupd (%r10,%rsi,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rsi,8)
    addq    $4, %rsi
    jmp     .L3_j_vec

.L3_j_scalar:
    cmpq    %r15, %rsi                # j < nl ?
    jge     .L3_j_done
    movsd   (%rdx,%rsi,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r10,%rsi,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10,%rsi,8)
    incq    %rsi
    jmp     .L3_j_scalar

.L3_j_done:
    incq    %rcx
    jmp     .L3_k_loop

.L3_k_done:
    incq    %rax
    jmp     .L3_i_loop

.L3_i_done:

    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    vzeroupper
    addq    $8, %rsp                  # discard saved E slot
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mm3, .-mm3
