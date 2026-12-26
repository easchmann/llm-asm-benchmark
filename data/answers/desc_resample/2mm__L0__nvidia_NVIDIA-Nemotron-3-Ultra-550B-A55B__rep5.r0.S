.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Save arguments and callee-saved registers */
    mov     r12, rdi                /* ni */
    mov     r13, rsi                /* nj */
    mov     r14, rdx                /* nk */
    mov     r15, rcx                /* nl */
    mov     rbx, r8                 /* tmp */
    mov     r8, r9                  /* A */
    mov     r9, [rsp+8]             /* B (7th integer arg) */
    mov     r10, [rsp+16]           /* C (8th integer arg) */
    mov     r11, [rsp+24]           /* D (9th integer arg) */
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r10
    push    r11

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd ymm0, xmm0         /* alpha */
    vbroadcastsd ymm1, xmm1         /* beta */

    /* Precompute nj*8 and nl*8 */
    mov     r10, r13
    shl     r10, 3                  /* r10 = nj*8 */
    mov     r11, r15
    shl     r11, 3                  /* r11 = nl*8 */

    /* ================================================================
     * Part 1: tmp = alpha * A * B
     * tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
     * ================================================================ */
    xor     rdi, rdi                /* i = 0 */
    mov     rdx, r8                 /* A_row = A_ptr */

.L_loop_i1:
    cmp     rdi, r12
    jge     .L_end_loop_i1

    /* Zero tmp row (rbx) */
    vxorps  ymm2, ymm2, ymm2
    mov     rcx, r13
    shr     rcx, 2
    test    rcx, rcx
    jz      .L_zero_rem1
    xor     r8, r8                  /* byte offset */
.L_vec_zero1:
    vmovupd [rbx + r8], ymm2
    add     r8, 32
    dec     rcx
    jnz     .L_vec_zero1
.L_zero_rem1:
    mov     rcx, r13
    and     rcx, 3
    test    rcx, rcx
    jz      .L_zero_done1
.L_scalar_zero1:
    mov     qword [rbx + r8], 0
    add     r8, 8
    dec     rcx
    jnz     .L_scalar_zero1
.L_zero_done1:

    /* B_row = B_ptr */
    mov     rax, r9

    xor     rsi, rsi                /* k = 0 */
.L_loop_k1:
    cmp     rsi, r14
    jge     .L_end_loop_k1

    /* Load a_ik, compute alpha*a_ik, broadcast */
    vmovsd  xmm2, [rdx]
    vmulsd  xmm2, xmm2, xmm0
    vbroadcastsd ymm2, xmm2

    /* Vector loop over j */
    mov     rcx, r13
    shr     rcx, 2
    test    rcx, rcx
    jz      .L_vec_done1
    xor     r8, r8
.L_vec_loop1:
    vmovupd ymm3, [rax + r8]        /* B */
    vmovupd ymm4, [rbx + r8]        /* tmp */
    vfmadd231pd ymm4, ymm2, ymm3    /* tmp += (alpha*a_ik) * B */
    vmovupd [rbx + r8], ymm4
    add     r8, 32
    dec     rcx
    jnz     .L_vec_loop1
.L_vec_done1:
    /* Remainder j */
    mov     rcx, r13
    and     rcx, 3
    test    rcx, rcx
    jz      .L_rem_done1
.L_scalar_loop1:
    vmovsd  xmm3, [rax + r8]
    vmovsd  xmm4, [rbx + r8]
    vmulsd  xmm3, xmm3, xmm2
    vaddsd  xmm4, xmm4, xmm3
    vmovsd  [rbx + r8], xmm4
    add     r8, 8
    dec     rcx
    jnz     .L_scalar_loop1
.L_rem_done1:

    add     rdx, 8                  /* A_row += 8 */
    add     rax, r10                /* B_row += nj*8 */
    inc     rsi
    jmp     .L_loop_k1
.L_end_loop_k1:

    add     rbx, r10                /* tmp_row += nj*8 */
    inc     rdi
    jmp     .L_loop_i1
.L_end_loop_i1:

    /* ================================================================
     * Part 2: D = beta * D + tmp * C
     * D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
     * ================================================================ */
    /* Reload tmp_ptr, C_ptr, D_ptr from stack */
    mov     rbx, [rsp+48]           /* tmp_ptr */
    mov     r9, [rsp+8]             /* C_ptr */
    mov     r8, [rsp]               /* D_ptr */

    xor     rdi, rdi                /* i = 0 */
    mov     rdx, r8                 /* D_row = D_ptr */

.L_loop_i2:
    cmp     rdi, r12
    jge     .L_end_loop_i2

    /* Scale D_row by beta */
    mov     rcx, r15
    shr     rcx, 2
    test    rcx, rcx
    jz      .L_scale_rem2
    xor     r14, r14                /* byte offset */
.L_scale_vec2:
    vmovupd ymm2, [rdx + r14]
    vmulpd  ymm2, ymm2, ymm1
    vmovupd [rdx + r14], ymm2
    add     r14, 32
    dec     rcx
    jnz     .L_scale_vec2
.L_scale_rem2:
    mov     rcx, r15
    and     rcx, 3
    test    rcx, rcx
    jz      .L_scale_done2
.L_scale_scalar2:
    vmovsd  xmm2, [rdx + r14]
    vmulsd  xmm2, xmm2, xmm1
    vmovsd  [rdx + r14], xmm2
    add     r14, 8
    dec     rcx
    jnz     .L_scale_scalar2
.L_scale_done2:

    /* Loop over k (0..nj-1) */
    xor     rsi, rsi                /* k = 0 */
    mov     rax, r9                 /* C_row = C_ptr */
.L_loop_k2:
    cmp     rsi, r13
    jge     .L_end_loop_k2

    /* Load tmp_ik and broadcast */
    vmovsd  xmm2, [rbx + rsi*8]
    vbroadcastsd ymm2, xmm2

    /* Vector loop over j (0..nl-1) */
    mov     rcx, r15
    shr     rcx, 2
    test    rcx, rcx
    jz      .L_vec_done_k2
    xor     r14, r14
.L_vec_loop_k2:
    vmovupd ymm3, [rax + r14]       /* C */
    vmovupd ymm4, [rdx + r14]       /* D */
    vfmadd231pd ymm4, ymm2, ymm3    /* D += tmp_ik * C */
    vmovupd [rdx + r14], ymm4
    add     r14, 32
    dec     rcx
    jnz     .L_vec_loop_k2
.L_vec_done_k2:
    /* Remainder j */
    mov     rcx, r15
    and     rcx, 3
    test    rcx, rcx
    jz      .L_rem_done_k2
.L_rem_loop_k2:
    vmovsd  xmm3, [rax + r14]
    vmovsd  xmm4, [rdx + r14]
    vmulsd  xmm3, xmm3, xmm2
    vaddsd  xmm4, xmm4, xmm3
    vmovsd  [rdx + r14], xmm4
    add     r14, 8
    dec     rcx
    jnz     .L_rem_loop_k2
.L_rem_done_k2:

    add     rax, r11                /* C_row += nl*8 */
    inc     rsi
    jmp     .L_loop_k2
.L_end_loop_k2:

    add     rbx, r10                /* tmp_row += nj*8 */
    add     rdx, r11                /* D_row += nl*8 */
    inc     rdi
    jmp     .L_loop_i2
.L_end_loop_i2:

    /* Restore callee-saved registers */
    pop     r11
    pop     r10
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.size mm2, .-mm2
