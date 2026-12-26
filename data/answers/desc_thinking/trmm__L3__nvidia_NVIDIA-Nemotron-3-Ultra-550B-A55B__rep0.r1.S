.section .text
.globl trmm
.type trmm, @function
.cfi_startproc
trmm:
    /* Prologue: save callee-saved registers */
    push    %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    mov     %rsp, %rbp
    push    %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24

    /* Copy arguments to caller-saved registers for convenience */
    mov     %rdi, %r8          /* r8 = m */
    mov     %rsi, %r9          /* r9 = n */
    mov     %rdx, %r10         /* r10 = A */
    mov     %rcx, %r11         /* r11 = B */

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd  %xmm0, %ymm0

    /* ------------------------------------------------------------
     * First pass: scale B by alpha (B = alpha * B)
     * ------------------------------------------------------------ */
    xor     %rax, %rax         /* row index i = 0 */
scale_outer_loop:
    cmp     %rax, %r8
    jge     scale_done

    /* Compute pointer to row i of B: B + i * n */
    mov     %rax, %r12
    imul    %r9, %r12
    add     %r11, %r12         /* r12 = &B[i][0] */

    xor     %rcx, %rcx         /* column index j = 0 */
scale_vec_loop:
    cmp     %rcx, %r9
    jge     scale_rem_loop

    vmovupd (%r12,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rcx,8)
    add     $4, %rcx
    jmp     scale_vec_loop

scale_rem_loop:
    cmp     %rcx, %r9
    jge     scale_next_row
    movsd   (%r12,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r12,%rcx,8)
    inc     %rcx
    jmp     scale_rem_loop

scale_next_row:
    inc     %rax
    jmp     scale_outer_loop
scale_done:

    /* ------------------------------------------------------------
     * Second pass: B = A^T * B   (A is unit lower triangular)
     * We compute for i = m-1 down to 0:
     *     for k = i+1 to m-1:
     *         B[i] += A[k][i] * B[k]
     * ------------------------------------------------------------ */
    mov     %r8, %rdi          /* i = m */
    dec     %rdi               /* i = m-1 */
    jmp     tri_i_check

tri_i_loop:
    /* Pointer to row i of B (destination) */
    mov     %rdi, %r12
    imul    %r9, %r12
    add     %r11, %r12         /* r12 = &B[i][0] */

    /* Inner loop over k = i+1 .. m-1 */
    mov     %rdi, %rsi
    inc     %rsi               /* k = i+1 */
    jmp     tri_k_check

tri_k_loop:
    /* Load scalar A[k][i] = A[k*m + i] */
    mov     %rsi, %rax
    imul    %r8, %rax
    add     %rdi, %rax         /* rax = k*m + i */
    movsd   (%r10,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  /* broadcast to ymm1 */

    /* Pointer to row k of B (source) */
    mov     %rsi, %rcx
    imul    %r9, %rcx
    add     %r11, %rcx         /* rcx = &B[k][0] */

    /* Vector SAXPY: B[i] += A[k][i] * B[k] */
    xor     %rdx, %rdx         /* j = 0 */
tri_vec_loop:
    cmp     %rdx, %r9
    jge     tri_rem_loop

    vmovupd (%r12,%rdx,8), %ymm2
    vmovupd (%rcx,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rdx,8)
    add     $4, %rdx
    jmp     tri_vec_loop

tri_rem_loop:
    cmp     %rdx, %r9
    jge     tri_k_next
    movsd   (%r12,%rdx,8), %xmm2
    vmulsd  %xmm1, (%rcx,%rdx,8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r12,%rdx,8)
    inc     %rdx
    jmp     tri_rem_loop

tri_k_next:
    inc     %rsi
tri_k_check:
    cmp     %rsi, %r8
    jl      tri_k_loop

    /* Next i */
    dec     %rdi
tri_i_check:
    cmp     $0, %rdi
    jge     tri_i_loop

    /* Epilogue */
    pop     %r12
    .cfi_def_cfa_offset 16
    pop     %rbp
    .cfi_def_cfa_offset 8
    ret

.cfi_endproc
.size trmm, .-trmm
