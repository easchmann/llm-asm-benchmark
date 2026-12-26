.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %rbx, -8
    .cfi_offset %rbp, -16
    .cfi_offset %r12, -24
    .cfi_offset %r13, -32
    .cfi_offset %r14, -40
    .cfi_offset %r15, -48

    /* Register arguments:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl
       xmm0 = alpha, xmm1 = beta
       r8 = tmp, r9 = A
       Stack arguments (after return address): B, C, D
    */
    /* Move register arguments to callee-saved registers */
    mov     %rdi, %rbx        /* ni  */
    mov     %rsi, %rbp        /* nj  */
    mov     %rdx, %r12        /* nk  */
    mov     %rcx, %r13        /* nl  */
    mov     %r8,  %r14        /* tmp */
    mov     %r9,  %r15        /* A   */

    /* Load stack arguments B, C, D */
    mov     56(%rsp), %r8     /* B */
    mov     64(%rsp), %r9     /* C */
    mov     72(%rsp), %r10    /* D */

    /* Broadcast beta for later scaling of D */
    vbroadcastsd %xmm1, %ymm3     /* ymm3 = beta */

    /* ============================================================
       First kernel: tmp = alpha * A * B
       A: ni x nk (r15), B: nk x nj (r8), tmp: ni x nj (r14)
       ============================================================ */

    /* Zero tmp */
    xor     %r11, %r11                /* i = 0 */
.zero_i_loop:
    mov     %r11, %rax
    imul    %rbp, %rax                /* i * nj */
    lea     (%r14,%rax,8), %rdi       /* base_tmp_i */
    mov     %rbp, %rcx
    shr     $2, %rcx                  /* nj/4 */
    test    %rcx, %rcx
    jz      .zero_rem
    vxorpd  %ymm0, %ymm0, %ymm0
.zero_vec_loop:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jnz     .zero_vec_loop
.zero_rem:
    mov     %rbp, %rcx
    and     $3, %rcx                  /* nj%4 */
    jz      .zero_next
.zero_scalar_loop:
    movq    $0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .zero_scalar_loop
.zero_next:
    inc     %r11
    cmp     %rbx, %r11
    jne     .zero_i_loop

    /* Main multiplication: tmp += alpha * A * B */
    xor     %r11, %r11                /* i = 0 */
.outer_i_loop:
    /* base_A_i = A + i * nk * 8 */
    mov     %r11, %rax
    imul    %r12, %rax                /* i * nk */
    lea     (%r15,%rax,8), %rsi       /* base_A_i */

    /* base_tmp_i = tmp + i * nj * 8 */
    mov     %r11, %rax
    imul    %rbp, %rax                /* i * nj */
    lea     (%r14,%rax,8), %rdi       /* base_tmp_i */

    xor     %rdx, %rdx                /* k = 0 */
.k_loop:
    /* Load a = A[i*nk + k] and scale by alpha */
    movsd   (%rsi,%rdx,8), %xmm4
    mulsd   %xmm0, %xmm4              /* xmm4 = a * alpha */
    vbroadcastsd %xmm4, %ymm4         /* ymm4 = broadcast(a*alpha) */

    /* base_B_k = B + k * nj * 8 */
    mov     %rdx, %rax
    imul    %rbp, %rax                /* k * nj */
    lea     (%r8,%rax,8), %rax        /* base_B_k */

    /* Vector loop over j */
    push    %rdi                      /* save base_tmp_i */
    mov     %rbp, %rcx
    shr     $2, %rcx                  /* nj/4 */
    test    %rcx, %rcx
    jz      .k_remainder
.j_vec_loop:
    vmovupd (%rax), %ymm5             /* load B */
    vmovupd (%rdi), %ymm6             /* load tmp */
    vmulpd  %ymm4, %ymm5, %ymm5       /* B * a_scaled */
    vaddpd  %ymm5, %ymm6, %ymm6       /* tmp + ... */
    vmovupd %ymm6, (%rdi)             /* store tmp */
    add     $32, %rax
    add     $32, %rdi
    dec     %rcx
    jnz     .j_vec_loop
.k_remainder:
    mov     %rbp, %rcx
    and     $3, %rcx                  /* nj%4 */
    jz      .k_after_j
.j_scalar_loop:
    movsd   (%rax), %xmm5
    mulsd   %xmm4, %xmm5              /* xmm4 holds a*alpha in low 64 bits */
    addsd   (%rdi), %xmm5
    movsd   %xmm5, (%rdi)
    add     $8, %rax
    add     $8, %rdi
    dec     %rcx
    jnz     .j_scalar_loop
.k_after_j:
    pop     %rdi                      /* restore base_tmp_i */
    inc     %rdx
    cmp     %r12, %rdx
    jne     .k_loop

    inc     %r11
    cmp     %rbx, %r11
    jne     .outer_i_loop

    /* ============================================================
       Second kernel: D = beta * D + tmp * C
       tmp: ni x nj (r14), C: nj x nl (r9), D: ni x nl (r10)
       ============================================================ */

    /* Scale D by beta */
    xor     %r11, %r11                /* i = 0 */
.scale_i_loop:
    mov     %r11, %rax
    imul    %r13, %rax                /* i * nl */
    lea     (%r10,%rax,8), %rdi       /* base_D_i */
    mov     %r13, %rcx
    shr     $2, %rcx                  /* nl/4 */
    test    %rcx, %rcx
    jz      .scale_rem
.scale_vec_loop:
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0       /* * beta */
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jnz     .scale_vec_loop
.scale_rem:
    mov     %r13, %rcx
    and     $3, %rcx                  /* nl%4 */
    jz      .scale_next
.scale_scalar_loop:
    movsd   (%rdi), %xmm0
    mulsd   %xmm1, %xmm0              /* * beta */
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .scale_scalar_loop
.scale_next:
    inc     %r11
    cmp     %rbx, %r11
    jne     .scale_i_loop

    /* Accumulate tmp * C into D */
    xor     %r11, %r11                /* i = 0 */
.accum_i_loop:
    /* base_tmp_i = tmp + i * nj * 8 */
    mov     %r11, %rax
    imul    %rbp, %rax                /* i * nj */
    lea     (%r14,%rax,8), %rsi       /* base_tmp_i */

    /* base_D_i = D + i * nl * 8 */
    mov     %r11, %rax
    imul    %r13, %rax                /* i * nl */
    lea     (%r10,%rax,8), %rdi       /* base_D_i */

    xor     %rdx, %rdx                /* k = 0 */
.accum_k_loop:
    /* Load t = tmp[i*nj + k] and broadcast */
    movsd   (%rsi,%rdx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* base_C_k = C + k * nl * 8 */
    mov     %rdx, %rax
    imul    %r13, %rax                /* k * nl */
    lea     (%r9,%rax,8), %rax        /* base_C_k */

    push    %rdi                      /* save base_D_i */
    mov     %r13, %rcx
    shr     $2, %rcx                  /* nl/4 */
    test    %rcx, %rcx
    jz      .accum_rem
.accum_vec_loop:
    vmovupd (%rax), %ymm5             /* load C */
    vmovupd (%rdi), %ymm6             /* load D */
    vmulpd  %ymm4, %ymm5, %ymm5       /* C * t */
    vaddpd  %ymm5, %ymm6, %ymm6       /* D + ... */
    vmovupd %ymm6, (%rdi)             /* store D */
    add     $32, %rax
    add     $32, %rdi
    dec     %rcx
    jnz     .accum_vec_loop
.accum_rem:
    mov     %r13, %rcx
    and     $3, %rcx                  /* nl%4 */
    jz      .accum_after_j
.accum_scalar_loop:
    movsd   (%rax), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   (%rdi), %xmm5
    movsd   %xmm5, (%rdi)
    add     $8, %rax
    add     $8, %rdi
    dec     %rcx
    jnz     .accum_scalar_loop
.accum_after_j:
    pop     %rdi                      /* restore base_D_i */
    inc     %rdx
    cmp     %rbp, %rdx
    jne     .accum_k_loop

    inc     %r11
    cmp     %rbx, %r11
    jne     .accum_i_loop

    /* Epilogue */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size mm2, .-mm2
