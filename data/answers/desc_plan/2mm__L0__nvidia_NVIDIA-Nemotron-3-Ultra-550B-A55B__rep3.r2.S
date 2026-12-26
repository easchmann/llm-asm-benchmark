.section .text
.global mm2
.type mm2, @function

mm2:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ----------------------------------------------------------*/
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ------------------------------------------------------------
     * Argument register mapping (System V AMD64 ABI)
     * RDI = ni, RSI = nj, RDX = nk, RCX = nl
     * XMM0 = alpha, XMM1 = beta
     * R8 = tmp, R9 = A
     * Stack: B at 8(%rsp), C at 16(%rsp), D at 24(%rsp) relative to entry %rsp
     * After 6 pushes, original %rsp = %rsp + 48
     * ----------------------------------------------------------*/
    mov     %rdi, %r12          /* %r12 = ni */
    mov     %rsi, %r13          /* %r13 = nj */
    mov     %rdx, %r14          /* %r14 = nk */
    mov     %rcx, %r15          /* %r15 = nl */
    mov     %r8,  %rbx          /* %rbx = tmp (base) */
    mov     %r9,  %rbp          /* %rbp = A   (base) */
    mov     56(%rsp), %r8       /* %r8  = B   (base) */
    mov     64(%rsp), %r9       /* %r9  = C   (base) */
    mov     72(%rsp), %r10      /* %r10 = D   (base) */

    /* Broadcast alpha and beta to full YMM registers */
    vbroadcastsd    %xmm0, %ymm0        /* %ymm0 = 4×alpha */
    vbroadcastsd    %xmm1, %ymm1        /* %ymm1 = 4×beta  */

    /* Precompute vector loop bounds (largest multiple of 4 <= nj/nl) */
    mov     %r13, %rax
    and     $-4, %rax
    mov     %rax, %r11          /* %r11 = nj_vec = nj & ~3 */
    mov     %r15, %rax
    and     $-4, %rax
    mov     %rax, %rcx          /* %rcx = nl_vec = nl & ~3 */

    /* Initialize row pointers for i=0 */
    mov     %rbx, %rsi          /* %rsi = tmp_row */
    mov     %rbp, %rdi          /* %rdi = A_row   */
    mov     %r10, %rdx          /* %rdx = D_row   */
    xor     %rax, %rax          /* i = 0 */

.loop_i:
    cmp     %r12, %rax
    jge     .end_i

    /* ============================================================
     * Phase 1: tmp = alpha * A * B
     * tmp_row[%rsi] gets zeroed, then rank-1 updated for each k.
     * ============================================================*/

    /* Zero tmp_row[0..nj-1] */
    vxorpd  %ymm4, %ymm4, %ymm4         /* %ymm4 = 0 */
    xor     %r8, %r8                    /* j = 0 */
.zero_tmp_vec:
    cmp     %r11, %r8
    jge     .zero_tmp_scalar
    vmovupd %ymm4, (%rsi,%r8,8)         /* store 4 zeros */
    add     $4, %r8
    jmp     .zero_tmp_vec
.zero_tmp_scalar:
    cmp     %r13, %r8
    jge     .zero_tmp_done
    movq    $0, (%rsi,%r8,8)
    inc     %r8
    jmp     .zero_tmp_scalar
.zero_tmp_done:

    /* Middle loop over k */
    xor     %r9, %r9                    /* k = 0 */
    mov     56(%rsp), %r10              /* %r10 = B_row (starts at B base) */
.loop_k1:
    cmp     %r14, %r9
    jge     .end_k1

    /* Load A_ik = A_row[k], multiply by alpha, broadcast */
    vmovsd  (%rdi,%r9,8), %xmm3         /* A_ik */
    vmulsd  %xmm0, %xmm3, %xmm3         /* alpha * A_ik (xmm0 holds scalar alpha) */
    vmovapd %xmm3, %xmm5                /* save scalar for remainder loop */
    vbroadcastsd %xmm3, %ymm2           /* %ymm2 = 4×(alpha*A_ik) */

    /* Inner vector loop over j */
    xor     %r8, %r8                    /* j = 0 */
.loop_j1_vec:
    cmp     %r11, %r8
    jge     .loop_j1_scalar
    vmovupd (%r10,%r8,8), %ymm3         /* load 4 B elements */
    vmovupd (%rsi,%r8,8), %ymm4         /* load 4 tmp elements */
    vfmadd231pd %ymm2, %ymm3, %ymm4     /* tmp += (alpha*A_ik) * B */
    vmovupd %ymm4, (%rsi,%r8,8)         /* store updated tmp */
    add     $4, %r8
    jmp     .loop_j1_vec
.loop_j1_scalar:
    cmp     %r13, %r8
    jge     .end_j1
    movsd   (%r10,%r8,8), %xmm3         /* B_kj */
    mulsd   %xmm5, %xmm3                /* (alpha*A_ik) * B_kj */
    addsd   (%rsi,%r8,8), %xmm3         /* + tmp_ij */
    movsd   %xmm3, (%rsi,%r8,8)         /* store */
    inc     %r8
    jmp     .loop_j1_scalar
.end_j1:

    /* Next k: advance B_row by nj*8 bytes */
    lea     (%r10,%r13,8), %r10
    inc     %r9
    jmp     .loop_k1
.end_k1:

    /* ============================================================
     * Phase 2: D = beta*D + tmp*C
     * First scale D_row by beta, then rank-1 updates for each k.
     * ============================================================*/

    /* Scale D_row by beta */
    xor     %r8, %r8                    /* j = 0 */
.scale_d_vec:
    cmp     %rcx, %r8                   /* nl_vec */
    jge     .scale_d_scalar
    vmovupd (%rdx,%r8,8), %ymm4         /* load 4 D elements */
    vmulpd  %ymm1, %ymm4, %ymm4         /* multiply by beta */
    vmovupd %ymm4, (%rdx,%r8,8)         /* store */
    add     $4, %r8
    jmp     .scale_d_vec
.scale_d_scalar:
    cmp     %r15, %r8                   /* nl */
    jge     .scale_d_done
    movsd   (%rdx,%r8,8), %xmm4
    mulsd   %xmm1, %xmm4                /* xmm1 holds scalar beta */
    movsd   %xmm4, (%rdx,%r8,8)
    inc     %r8
    jmp     .scale_d_scalar
.scale_d_done:

    /* Middle loop over k */
    xor     %r9, %r9                    /* k = 0 */
    mov     %r9, %r10                   /* %r10 = C_row (starts at C base) */
    mov     64(%rsp), %r10              /* reload C base */
.loop_k2:
    cmp     %r13, %r9                   /* nj */
    jge     .end_k2

    /* Load tmp_ik, broadcast */
    vmovsd  (%rsi,%r9,8), %xmm3         /* tmp_ik */
    vmovapd %xmm3, %xmm5                /* save for remainder */
    vbroadcastsd %xmm3, %ymm2           /* %ymm2 = 4×tmp_ik */

    /* Inner vector loop over j */
    xor     %r8, %r8                    /* j = 0 */
.loop_j2_vec:
    cmp     %rcx, %r8                   /* nl_vec */
    jge     .loop_j2_scalar
    vmovupd (%r10,%r8,8), %ymm3         /* load 4 C elements */
    vmovupd (%rdx,%r8,8), %ymm4         /* load 4 D elements */
    vfmadd231pd %ymm2, %ymm3, %ymm4     /* D += tmp_ik * C */
    vmovupd %ymm4, (%rdx,%r8,8)         /* store updated D */
    add     $4, %r8
    jmp     .loop_j2_vec
.loop_j2_scalar:
    cmp     %r15, %r8                   /* nl */
    jge     .end_j2
    movsd   (%r10,%r8,8), %xmm3         /* C_kj */
    mulsd   %xmm5, %xmm3                /* tmp_ik * C_kj */
    addsd   (%rdx,%r8,8), %xmm3         /* + D_ij */
    movsd   %xmm3, (%rdx,%r8,8)         /* store */
    inc     %r8
    jmp     .loop_j2_scalar
.end_j2:

    /* Next k: advance C_row by nl*8 bytes */
    lea     (%r10,%r15,8), %r10
    inc     %r9
    jmp     .loop_k2
.end_k2:

    /* ------------------------------------------------------------
     * Advance row pointers for next i
     * ----------------------------------------------------------*/
    lea     (%rsi,%r13,8), %rsi         /* tmp_row += nj*8 */
    lea     (%rdi,%r14,8), %rdi         /* A_row   += nk*8 */
    lea     (%rdx,%r15,8), %rdx         /* D_row   += nl*8 */
    inc     %rax
    jmp     .loop_i

.end_i:
    vzeroupper

    /* ------------------------------------------------------------
     * Epilogue
     * ----------------------------------------------------------*/
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm2, .-mm2
