/*
 * mm2: computes D = alpha * A * B * C + beta * D
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch)
 * All matrices row-major.
 * Uses AVX2 (256-bit) for vectorization.
 */
.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers and set up frame */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp          /* space for two spill slots */

    /* Load stack arguments (B, C, D) */
    mov     32(%rbp), %r10     /* B */
    mov     24(%rbp), %r11     /* C */
    mov     16(%rbp), %r12     /* D */

    /* Save C base to spill slot (%rsp) */
    mov     %r11, (%rsp)

    /* Copy register arguments to preserved registers */
    mov     %rdi, %r13         /* ni */
    mov     %rsi, %r14         /* nj */
    mov     %rdx, %r15         /* nk */
    mov     %rcx, %rbx         /* nl */
    /* r8 = tmp, r9 = A already in registers */
    /* xmm0 = alpha, xmm1 = beta */

    /* Zero tmp (ni * nj elements) */
    mov     %r13, %rax
    imul    %r14, %rax         /* total = ni * nj */
    mov     %rax, %rcx
    shr     $2, %rcx           /* vec_count = total / 4 */
    mov     %rax, %rdx
    and     $3, %rdx           /* rem_count = total % 4 */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rsi, %rsi         /* index */
    test    %rcx, %rcx
    jz      1f
0:  vmovupd %ymm0, (%r8,%rsi,8)
    add     $4, %rsi
    dec     %rcx
    jnz     0b
1:  test    %rdx, %rdx
    jz      2f
0:  vmovsd  %xmm0, (%r8,%rsi,8)
    inc     %rsi
    dec     %rdx
    jnz     0b
2:

    /* Compute vec_nj = nj / 4, store in r11 */
    mov     %r14, %rax
    shr     $2, %rax
    mov     %rax, %r11

    /* Spill A base to 8(%rsp) */
    mov     %r9, 8(%rsp)

    /* Broadcast alpha to ymm1 */
    vbroadcastsd %xmm0, %ymm1

    /* ========== First multiplication: tmp = alpha * A * B ========== */
    xor     %rdi, %rdi         /* i = 0 */
loop_i1:
    cmp     %rdi, %r13
    jge     end_i1

    /* A_row = A + i * nk */
    mov     %rdi, %rax
    imul    %r15, %rax
    add     8(%rsp), %rax      /* A base from spill */
    mov     %rax, %rdx

    /* tmp_row = tmp + i * nj */
    mov     %rdi, %rax
    imul    %r14, %rax
    add     %r8, %rax
    mov     %rax, %rcx

    xor     %rsi, %rsi         /* k = 0 */
loop_k1:
    cmp     %rsi, %r15
    jge     end_k1

    /* Load A[i][k], broadcast, multiply by alpha */
    vmovsd  (%rdx,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2    /* ymm2 = alpha * A[i][k] */

    /* B_row = B + k * nj */
    mov     %rsi, %rax
    imul    %r14, %rax
    add     %r10, %rax
    mov     %rax, %r9               /* B_ptr */

    /* tmp_ptr = tmp_row */
    mov     %rcx, %rbp

    /* Vector loop over j (4 doubles per iteration) */
    mov     %r11, %rax
    test    %rax, %rax
    jz      remainder_j1
vec_loop_j1:
    vmovupd (%r9), %ymm3
    vmovupd (%rbp), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp)
    add     $32, %r9
    add     $32, %rbp
    dec     %rax
    jnz     vec_loop_j1

remainder_j1:
    /* remainder = nj - 4*vec_nj */
    mov     %r14, %rax
    sub     %r11, %rax
    sub     %r11, %rax
    sub     %r11, %rax
    sub     %r11, %rax
    test    %rax, %rax
    jz      end_k1_inner
scalar_loop_j1:
    vmovsd  (%r9), %xmm3
    vmovsd  (%rbp), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp)
    add     $8, %r9
    add     $8, %rbp
    dec     %rax
    jnz     scalar_loop_j1

end_k1_inner:
    inc     %rsi
    jmp     loop_k1

end_k1:
    inc     %rdi
    jmp     loop_i1

end_i1:

    /* ========== Second multiplication: D = tmp * C + beta * D ========== */
    /* Restore C base */
    mov     (%rsp), %r11

    /* Broadcast beta to ymm2 */
    vbroadcastsd %xmm1, %ymm2

    /* Compute vec_nl = nl / 4, store in r9 */
    mov     %rbx, %rax
    shr     $2, %rax
    mov     %rax, %r9

    xor     %rdi, %rdi         /* i = 0 */
loop_i2:
    cmp     %rdi, %r13
    jge     end_i2

    /* D_row = D + i * nl */
    mov     %rdi, %rax
    imul    %rbx, %rax
    add     %r12, %rax
    mov     %rax, %rcx

    /* Scale D_row by beta */
    mov     %rcx, %rdx
    mov     %r9, %rax
    test    %rax, %rax
    jz      scale_rem
scale_vec:
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    add     $32, %rdx
    dec     %rax
    jnz     scale_vec
scale_rem:
    mov     %rbx, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      scale_done
scale_scalar:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    add     $8, %rdx
    dec     %rax
    jnz     scale_scalar
scale_done:

    /* Accumulate tmp * C */
    xor     %rsi, %rsi         /* j = 0 */
loop_j2:
    cmp     %rsi, %r14
    jge     end_j2

    /* tmp_val = tmp[i*nj + j] */
    mov     %rdi, %rax
    imul    %r14, %rax
    add     %rsi, %rax
    vmovsd  (%r8,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* C_row = C + j * nl */
    mov     %rsi, %rax
    imul    %rbx, %rax
    add     %r11, %rax
    mov     %rax, %r10               /* C_ptr */

    /* D_ptr = D_row */
    mov     %rcx, %rdx

    /* Vector loop over l */
    mov     %r9, %rax
    test    %rax, %rax
    jz      accum_rem
accum_vec:
    vmovupd (%r10), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx)
    add     $32, %r10
    add     $32, %rdx
    dec     %rax
    jnz     accum_vec

accum_rem:
    mov     %rbx, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      accum_done
accum_scalar:
    vmovsd  (%r10), %xmm4
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx)
    add     $8, %r10
    add     $8, %rdx
    dec     %rax
    jnz     accum_scalar

accum_done:
    inc     %rsi
    jmp     loop_j2

end_j2:
    inc     %rdi
    jmp     loop_i2

end_i2:

    /* Epilogue */
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
