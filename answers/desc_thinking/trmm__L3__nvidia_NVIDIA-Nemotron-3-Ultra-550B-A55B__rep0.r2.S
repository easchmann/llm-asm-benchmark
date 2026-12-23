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
    push    %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    push    %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    push    %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    /* Copy arguments to caller-saved registers for convenience */
    mov     %rdi, %r8          /* r8 = m */
    mov     %rsi, %r9          /* r9 = n */
    mov     %rdx, %r10         /* r10 = A */
    mov     %rcx, %r11         /* r11 = B */

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd  %xmm0, %ymm0

    /* Precompute n_vec = n & -4 (largest multiple of 4 <= n) */
    mov     %r9, %r12
    and     $-4, %r12          /* r12 = n_vec */

    /* ------------------------------------------------------------
     * First pass: scale B by alpha (B = alpha * B)
     * ------------------------------------------------------------ */
    xor     %rax, %rax         /* row index i = 0 */
scale_outer_loop:
    cmp     %rax, %r8
    jge     scale_done

    /* Compute pointer to row i of B: B + i * n */
    mov     %rax, %r13
    imul    %r9, %r13
    add     %r11, %r13         /* r13 = &B[i][0] */

    xor     %rcx, %rcx         /* column index j = 0 */
scale_vec_loop:
    cmp     %rcx, %r12
    jge     scale_rem_loop

    vmovupd (%r13,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rcx,8)
    add     $4, %rcx
    jmp     scale_vec_loop

scale_rem_loop:
    cmp     %rcx, %r9
    jge     scale_next_row
    vmovsd  (%r13,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rcx,8)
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
    mov     %rdi, %r13
    imul    %r9, %r13
    add     %r11, %r13         /* r13 = &B[i][0] */

    /* Inner loop over k = i+1 .. m-1 */
    mov     %rdi, %rsi
    inc     %rsi               /* k = i+1 */
    jmp     tri_k_check

tri_k_loop:
    /* Load scalar A[k][i] = A[k*m + i] */
    mov     %rsi, %rax
    imul    %r8, %rax
    add     %rdi, %rax         /* rax = k*m + i */
    vmovsd  (%r10,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  /* broadcast to ymm1 */

    /* Pointer to row k of B (source) */
    mov     %rsi, %rcx
    imul    %r9, %rcx
    add     %r11, %rcx         /* rcx = &B[k][0] */

    /* Vector SAXPY: B[i] += A[k][i] * B[k] */
    xor     %rdx, %rdx         /* j = 0 */
tri_vec_loop:
    cmp     %rdx, %r12
    jge     tri_rem_loop

    vmovupd (%r13,%rdx,8), %ymm2
    vmovupd (%rcx,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rdx,8)
    add     $4, %rdx
    jmp     tri_vec_loop

tri_rem_loop:
    cmp     %rdx, %r9
    jge     tri_k_next
    vmovsd  (%r13,%rdx,8), %xmm2        /* load B[i][j] */
    vmovsd  (%rcx,%rdx,8), %xmm3        /* load B[k][j] */
    vmulsd  %xmm1, %xmm3, %xmm3         /* xmm3 = A[k][i] * B[k][j] */
    vaddsd  %xmm3, %xmm2, %xmm2         /* xmm2 += xmm3 */
    vmovsd  %xmm2, (%r13,%rdx,8)        /* store B[i][j] */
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

    /* Clean up upper halves of YMM registers to avoid AVX-SSE transition penalty */
    vzeroupper

    /* Epilogue */
    pop     %r15
    .cfi_def_cfa_offset 40
    pop     %r14
    .cfi_def_cfa_offset 32
    pop     %r13
    .cfi_def_cfa_offset 24
    pop     %r12
    .cfi_def_cfa_offset 16
    pop     %rbp
    .cfi_def_cfa_offset 8
    ret

.cfi_endproc
.size trmm, .-trmm
