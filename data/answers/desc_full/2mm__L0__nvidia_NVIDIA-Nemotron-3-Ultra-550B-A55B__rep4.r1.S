.text
.globl mm2
.type mm2, @function
mm2:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers and incoming arguments
     * that we need later (ni, nl). Stack layout after pushes:
     *   rsp -> saved r15
     *   rsp+8 -> saved r14
     *   rsp+16 -> saved r13
     *   rsp+24 -> saved r12
     *   rsp+32 -> saved rbx
     *   rsp+40 -> saved rcx (nl)
     *   rsp+48 -> saved rdi (ni)
     *   rsp+56 -> return address
     *   rsp+64 -> B
     *   rsp+72 -> C
     *   rsp+80 -> D
     * ---------------------------------------------------------- */
    push    %rdi                    // save ni
    push    %rcx                    // save nl
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Load stack arguments B, C, D */
    mov     %r8,  %rbx              // tmp base  -> rbx
    mov     %r9,  %r12              // A base    -> r12
    mov     64(%rsp), %r13          // B base    -> r13
    mov     72(%rsp), %r14          // C base    -> r14
    mov     80(%rsp), %r15          // D base    -> r15

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0      // ymm0 = alpha
    vbroadcastsd  %xmm1, %ymm1      // ymm1 = beta

    /* ------------------------------------------------------------
     * Phase 1: tmp = alpha * A * B
     *   tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
     * ---------------------------------------------------------- */
    /* ni, nj, nk, nl are still in %rdi, %rsi, %rdx, %rcx (but we saved ni,nl) */
    /* We'll reload ni from stack for the outer loop counter */
    mov     48(%rsp), %rdi          // ni -> rdi (outer loop counter)

    /* Initialize row pointers */
    mov     %rbx, %r8               // tmp_row = tmp base
    mov     %r12, %r9               // A_row   = A base

    /* Outer loop over i */
.L_i_loop:
    test    %rdi, %rdi
    jz      .L_i_loop_end

    /* Zero tmp_row (length nj) */
    vxorpd  %ymm2, %ymm2, %ymm2     // zero vector
    mov     %r8, %rax               // pointer
    mov     %rsi, %rcx              // nj
    shr     $2, %rcx                // vector count
    test    %rcx, %rcx
    jz      .L_zero_scalar
.L_zero_vec:
    vmovupd %ymm2, (%rax)
    add     $32, %rax
    dec     %rcx
    jnz     .L_zero_vec
.L_zero_scalar:
    mov     %rsi, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      .L_zero_done
    vxorpd  %xmm2, %xmm2, %xmm2
    /* Compute start of remainder: (nj - count) * 8 bytes from row start */
    mov     %rsi, %rax              // nj
    sub     %rcx, %rax              // nj - count (elements)
    sal     $3, %rax                // byte offset
    add     %r8, %rax               // byte address
.L_zero_scalar_loop:
    vmovsd  %xmm2, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .L_zero_scalar_loop
.L_zero_done:

    /* Inner loop over k */
    xor     %r11, %r11              // k = 0
    mov     %r13, %r10              // B_row = B base

.L_k_loop:
    /* Load A[i,k] * alpha and broadcast */
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Vector loop over j */
    xor     %rax, %rax              // byte offset
    mov     %rsi, %rcx              // nj
    shr     $2, %rcx                // vector count
    test    %rcx, %rcx
    jz      .L_vec_done
.L_vec_loop:
    vmovupd (%r10,%rax), %ymm3      // load B vector
    vmovupd (%r8,%rax), %ymm4       // load tmp vector
    vmulpd  %ymm2, %ymm3, %ymm3     // B * a
    vaddpd  %ymm3, %ymm4, %ymm4     // tmp += ...
    vmovupd %ymm4, (%r8,%rax)       // store
    add     $32, %rax
    dec     %rcx
    jnz     .L_vec_loop
.L_vec_done:
    /* Scalar cleanup for j */
    mov     %rsi, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      .L_k_next
.L_scalar_loop:
    vmovsd  (%r10,%rax), %xmm3
    vmovsd  (%r8,%rax), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .L_scalar_loop

.L_k_next:
    /* Advance B_row to next k (stride_nj = nj*8) */
    lea     (%r10,%rsi,8), %r10
    inc     %r11
    cmp     %rdx, %r11              // nk in rdx
    jl      .L_k_loop

    /* Advance tmp_row and A_row to next i */
    lea     (%r8,%rsi,8), %r8       // tmp_row += nj*8
    lea     (%r9,%rdx,8), %r9       // A_row   += nk*8

    dec     %rdi
    jnz     .L_i_loop
.L_i_loop_end:

    /* ------------------------------------------------------------
     * Phase 2: D = beta * D + tmp * C
     *   D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
     * ---------------------------------------------------------- */
    /* Reload nl and ni */
    mov     40(%rsp), %rcx          // nl
    mov     48(%rsp), %rdi          // ni

    /* --- Scale D by beta --- */
    mov     %r15, %r8               // D_row = D base
    vbroadcastsd %xmm1, %ymm1       // ymm1 = beta (already broadcast, but ensure)

.L_scale_i_loop:
    test    %rdi, %rdi
    jz      .L_scale_done
    xor     %rax, %rax
    mov     %rcx, %r11
    shr     $2, %r11
    test    %r11, %r11
    jz      .L_scale_scalar
.L_scale_vec:
    vmovupd (%r8,%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax)
    add     $32, %rax
    dec     %r11
    jnz     .L_scale_vec
.L_scale_scalar:
    mov     %rcx, %r11
    and     $3, %r11
    test    %r11, %r11
    jz      .L_scale_next_row
.L_scale_scalar_loop:
    vmovsd  (%r8,%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax)
    add     $8, %rax
    dec     %r11
    jnz     .L_scale_scalar_loop
.L_scale_next_row:
    lea     (%r8,%rcx,8), %r8       // D_row += nl*8
    dec     %rdi
    jnz     .L_scale_i_loop
.L_scale_done:

    /* --- Accumulate tmp * C into D --- */
    mov     48(%rsp), %rdi          // ni
    mov     %r15, %r8               // D_row = D base
    mov     %rbx, %r9               // tmp_row = tmp base

.L_accum_i_loop:
    test    %rdi, %rdi
    jz      .L_accum_done

    xor     %r11, %r11              // k = 0
    mov     %r14, %r10              // C_row = C base

.L_accum_k_loop:
    /* Load tmp[i,k] and broadcast */
    vmovsd  (%r9,%r11,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Vector loop over j */
    xor     %rax, %rax
    mov     %rcx, %rdx              // nl
    shr     $2, %rdx
    test    %rdx, %rdx
    jz      .L_accum_vec_done
.L_accum_vec_loop:
    vmovupd (%r10,%rax), %ymm3      // load C vector
    vmovupd (%r8,%rax), %ymm4       // load D vector
    vmulpd  %ymm2, %ymm3, %ymm3     // C * t
    vaddpd  %ymm3, %ymm4, %ymm4     // D += ...
    vmovupd %ymm4, (%r8,%rax)       // store
    add     $32, %rax
    dec     %rdx
    jnz     .L_accum_vec_loop
.L_accum_vec_done:
    /* Scalar cleanup for j */
    mov     %rcx, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .L_accum_k_next
.L_accum_scalar_loop:
    vmovsd  (%r10,%rax), %xmm3
    vmovsd  (%r8,%rax), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax)
    add     $8, %rax
    dec     %rdx
    jnz     .L_accum_scalar_loop

.L_accum_k_next:
    /* Advance C_row to next k (stride_nl = nl*8) */
    lea     (%r10,%rcx,8), %r10
    inc     %r11
    cmp     %rsi, %r11              // nj in rsi
    jl      .L_accum_k_loop

    /* Next i */
    lea     (%r8,%rcx,8), %r8       // D_row   += nl*8
    lea     (%r9,%rsi,8), %r9       // tmp_row += nj*8
    dec     %rdi
    jnz     .L_accum_i_loop
.L_accum_done:

    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ---------------------------------------------------------- */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rcx                    // discard saved nl
    pop     %rdi                    // discard saved ni
    ret

.size mm2, .-mm2
