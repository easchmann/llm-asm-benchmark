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
    mov     64(%rsp), %r11      /* %r11 = C   (base) */
    mov     72(%rsp), %r9       /* %r9  = D   (base, becomes D_row) */

    /* Broadcast alpha and beta to full YMM registers */
    vbroadcastsd    %xmm0, %ymm0        /* %ymm0 = 4×alpha */
    vbroadcastsd    %xmm1, %ymm1        /* %ymm1 = 4×beta  */

    /* Initialize running row pointers for i=0 */
    mov     %rbx, %rsi          /* %rsi = tmp_row */
    mov     %rbp, %rdi          /* %rdi = A_row   */
    /* %r9 already holds D_row */
    xor     %rax, %rax          /* i = 0 */

.loop_i:
    cmp     %r12, %rax
    jge     .end_i

    /* ============================================================
     * Phase 1: tmp = alpha * A * B
     * tmp_row[%rsi] gets zeroed, then rank-1 updated for each k.
     * %r11 (C base) is free in phase 1, used as temporary for j+4.
     * ============================================================*/

    /* Zero tmp_row[0..nj-1] */
    vxorpd  %ymm4, %ymm4, %ymm4         /* %ymm4 = 0 */
    xor     %rdx, %rdx                  /* j = 0 */
.zero_tmp_vec:
    cmp     %r13, %rdx
    jge     .zero_tmp_scalar
    lea     4(%rdx), %r11               /* %r11 = j+4 (temporary) */
    cmp     %r13, %r11
    jg      .zero_tmp_scalar
    vmovupd %ymm4, (%rsi,%rdx,8)        /* store 4 zeros */
    add     $4, %rdx
    jmp     .zero_tmp_vec
.zero_tmp_scalar:
    cmp     %r13, %rdx
    jge     .zero_tmp_done
    movq    $0, (%rsi,%rdx,8)
    inc     %rdx
    jmp     .zero_tmp_scalar
.zero_tmp_done:

    /* Middle loop over k */
    xor     %rcx, %rcx                  /* k = 0 */
    mov     %r8, %r10                   /* %r10 = B_row (starts at B base) */
.loop_k1:
    cmp     %r14, %rcx
    jge     .end_k1

    /* Load A_ik = A_row[k], multiply by alpha, broadcast */
    vmovsd  (%rdi,%rcx,8), %xmm3        /* A_ik */
    vmulsd  %xmm0, %xmm3, %xmm3         /* alpha * A_ik (xmm0 holds scalar alpha) */
    vmovapd %xmm3, %xmm5                /* save scalar for remainder loop */
    vbroadcastsd %xmm3, %ymm2           /* %ymm2 = 4×(alpha*A_ik) */

    /* Inner vector loop over j */
    xor     %rdx, %rdx                  /* j = 0 */
.loop_j1_vec:
    cmp     %r13, %rdx
    jge     .loop_j1_scalar
    lea     4(%rdx), %r11
    cmp     %r13, %r11
    jg      .loop_j1_scalar
    vmovupd (%r10,%rdx,8), %ymm3        /* load 4 B elements */
    vmovupd (%rsi,%rdx,8), %ymm4        /* load 4 tmp elements */
    vfmadd231pd %ymm2, %ymm3, %ymm4     /* tmp += (alpha*A_ik) * B */
    vmovupd %ymm4, (%rsi,%rdx,8)        /* store updated tmp */
    add     $4, %rdx
    jmp     .loop_j1_vec
.loop_j1_scalar:
    cmp     %r13, %rdx
    jge     .end_j1
    movsd   (%r10,%rdx,8), %xmm3        /* B_kj */
    mulsd   %xmm5, %xmm3                /* (alpha*A_ik) * B_kj */
    addsd   (%rsi,%rdx,8), %xmm3        /* + tmp_ij */
    movsd   %xmm3, (%rsi,%rdx,8)        /* store */
    inc     %rdx
    jmp     .loop_j1_scalar
.end_j1:

    /* Next k: advance B_row by nj*8 bytes */
    lea     (%r10,%r13,8), %r10
    inc     %rcx
    jmp     .loop_k1
.end_k1:

    /* Reload C base (was in %r11, used as temporary in phase 1) */
    mov     64(%rsp), %r11

    /* ============================================================
     * Phase 2: D = beta*D + tmp*C
     * First scale D_row by beta, then rank-1 updates for each k.
     * %r10 (B base) is free in phase 2, used as temporary for j+4.
     * ============================================================*/

    /* Scale D_row by beta */
    xor     %rdx, %rdx                  /* j = 0 */
.scale_d_vec:
    cmp     %r15, %rdx
    jge     .scale_d_scalar
    lea     4(%rdx), %r10               /* %r10 = j+4 (temporary) */
    cmp     %r15, %r10
    jg      .scale_d_scalar
    vmovupd (%r9,%rdx,8), %ymm4         /* load 4 D elements */
    vmulpd  %ymm1, %ymm4, %ymm4         /* multiply by beta */
    vmovupd %ymm4, (%r9,%rdx,8)         /* store */
    add     $4, %rdx
    jmp     .scale_d_vec
.scale_d_scalar:
    cmp     %r15, %rdx
    jge     .scale_d_done
    movsd   (%r9,%rdx,8), %xmm4
    mulsd   %xmm1, %xmm4                /* xmm1 holds scalar beta */
    movsd   %xmm4, (%r9,%rdx,8)
    inc     %rdx
    jmp     .scale_d_scalar
.scale_d_done:

    /* Middle loop over k */
    xor     %rcx, %rcx                  /* k = 0 */
    mov     %r11, %r8                   /* %r8 = C_row (starts at C base) */
.loop_k2:
    cmp     %r13, %rcx                  /* nj */
    jge     .end_k2

    /* Load tmp_ik, broadcast */
    vmovsd  (%rsi,%rcx,8), %xmm3        /* tmp_ik */
    vmovapd %xmm3, %xmm5                /* save for remainder */
    vbroadcastsd %xmm3, %ymm2           /* %ymm2 = 4×tmp_ik */

    /* Inner vector loop over j */
    xor     %rdx, %rdx                  /* j = 0 */
.loop_j2_vec:
    cmp     %r15, %rdx
    jge     .loop_j2_scalar
    lea     4(%rdx), %r10
    cmp     %r15, %r10
    jg      .loop_j2_scalar
    vmovupd (%r8,%rdx,8), %ymm3         /* load 4 C elements */
    vmovupd (%r9,%rdx,8), %ymm4         /* load 4 D elements */
    vfmadd231pd %ymm2, %ymm3, %ymm4     /* D += tmp_ik * C */
    vmovupd %ymm4, (%r9,%rdx,8)         /* store updated D */
    add     $4, %rdx
    jmp     .loop_j2_vec
.loop_j2_scalar:
    cmp     %r15, %rdx
    jge     .end_j2
    movsd   (%r8,%rdx,8), %xmm3         /* C_kj */
    mulsd   %xmm5, %xmm3                /* tmp_ik * C_kj */
    addsd   (%r9,%rdx,8), %xmm3         /* + D_ij */
    movsd   %xmm3, (%r9,%rdx,8)         /* store */
    inc     %rdx
    jmp     .loop_j2_scalar
.end_j2:

    /* Next k: advance C_row by nl*8 bytes */
    lea     (%r8,%r15,8), %r8
    inc     %rcx
    jmp     .loop_k2
.end_k2:

    /* ------------------------------------------------------------
     * Advance row pointers for next i
     * ----------------------------------------------------------*/
    lea     (%rsi,%r13,8), %rsi         /* tmp_row += nj*8 */
    lea     (%rdi,%r14,8), %rdi         /* A_row   += nk*8 */
    lea     (%r9,%r15,8), %r9           /* D_row   += nl*8 */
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
