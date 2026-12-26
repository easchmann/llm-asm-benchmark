/* 
 * x86-64 assembly implementation of mm2
 * Computes D = beta*D + alpha*(A*B)*C using tmp as scratch for A*B
 * GNU assembler, AT&T syntax, System V AMD64 ABI
 */

.text
.global mm2
.type mm2, @function

mm2:
    /* ---------- Prologue & argument loading ---------- */
    /* Integer args: RDI=ni, RSI=nj, RDX=nk, RCX=nl
     * FP args:      XMM0=alpha, XMM1=beta
     * Pointer args: R8=tmp, R9=A, [RSP+8]=B, [RSP+16]=C, [RSP+24]=D
     */
    mov     r10, [rsp + 8]      /* B */
    mov     r11, [rsp + 16]     /* C */
    mov     rax, [rsp + 24]     /* D */

    push    rbx                 /* save callee-saved registers */
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    mov     rbx, rdi            /* ni */
    mov     r12, rsi            /* nj */
    mov     r13, rdx            /* nk */
    mov     r14, rcx            /* nl */
    mov     r15, rax            /* D_base */

    /* Save tmp, B, C on stack to free R8,R10,R11 */
    sub     rsp, 32
    mov     [rsp], r8           /* tmp_base */
    mov     [rsp + 8], r10      /* B_base */
    mov     [rsp + 16], r11     /* C_base */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd ymm0, xmm0     /* alpha */
    vbroadcastsd ymm1, xmm1     /* beta */

    /* Precompute strides for phase 1 */
    mov     r10, r12            /* nj */
    shl     r10, 3              /* r10 = stride_tmp = stride_B = nj*8 */
    mov     r11, r13            /* nk */
    shl     r11, 3              /* r11 = stride_A = nk*8 */

    /* ---------- Phase 1a: Zero tmp (ni x nj) ---------- */
    vxorpd  ymm2, ymm2, ymm2    /* zero vector */
    mov     rax, r8             /* row_tmp_ptr = tmp_base (r8 still holds tmp_base) */
    mov     rdi, 0              /* i = 0 */
.L_zero_i:
    mov     rcx, r12            /* nj */
    shr     rcx, 2              /* nj4 = nj/4 */
    test    rcx, rcx
    jz      .L_zero_rem
    mov     rdx, rax            /* ptr = row_tmp_ptr */
.L_zero_vec:
    vmovupd [rdx], ymm2
    add     rdx, 32
    dec     rcx
    jnz     .L_zero_vec
.L_zero_rem:
    mov     rcx, r12
    and     rcx, 3              /* nj % 4 */
    test    rcx, rcx
    jz      .L_zero_next_i
    /* rdx already points to remainder start */
.L_zero_scalar:
    vmovsd  [rdx], xmm2
    add     rdx, 8
    dec     rcx
    jnz     .L_zero_scalar
.L_zero_next_i:
    add     rax, r10            /* row_tmp_ptr += stride_tmp */
    inc     rdi
    cmp     rdi, rbx
    jl      .L_zero_i

    /* ---------- Phase 1b: tmp = A * B ---------- */
    /* Registers:
     * R8  = tmp_base (still), R9 = A_base
     * R10 = stride_tmp (=stride_B), R11 = stride_A
     * RBX = ni, R12 = nj, R13 = nk
     * [rsp+8] = B_base
     * RBP = row_tmp_ptr (callee-saved, saved on stack)
     * RAX = row_A_ptr, RDI = i, RSI = k, RCX = j_vec, RDX = row_B_ptr
     * R8,R9 used as running pointers in j_vec loop (overwritten, ok)
     */
    mov     rax, r9             /* row_A_ptr = A_base */
    mov     rbp, r8             /* row_tmp_ptr = tmp_base */
    mov     rdi, 0              /* i = 0 */
.L_ab_i:
    /* row_A_ptr and row_tmp_ptr set for this i */
    mov     rdx, [rsp + 8]      /* row_B_ptr = B_base */
    mov     rsi, 0              /* k = 0 */
.L_ab_k:
    /* Load A[i,k] and broadcast */
    movsd   xmm2, [rax + rsi*8]
    vbroadcastsd ymm2, xmm2

    /* Vectorized j loop */
    mov     rcx, r12
    shr     rcx, 2              /* nj4 */
    test    rcx, rcx
    jz      .L_ab_rem
    mov     r8, rdx             /* r8 = running B pointer */
    mov     r9, rbp             /* r9 = running tmp pointer */
.L_ab_j_vec:
    vmovupd ymm3, [r8]          /* B vector */
    vmovupd ymm4, [r9]          /* tmp vector */
    vmulpd  ymm3, ymm3, ymm2    /* B * a_ik */
    vaddpd  ymm4, ymm4, ymm3    /* tmp += ... */
    vmovupd [r9], ymm4          /* store tmp */
    add     r8, 32
    add     r9, 32
    dec     rcx
    jnz     .L_ab_j_vec

    /* Remainder j loop */
.L_ab_rem:
    mov     rcx, r12
    and     rcx, 3
    test    rcx, rcx
    jz      .L_ab_next_k
    /* r8, r9 already at remainder start */
.L_ab_scalar:
    movsd   xmm3, [r8]
    mulsd   xmm3, xmm2
    addsd   xmm3, [r9]
    movsd   [r9], xmm3
    add     r8, 8
    add     r9, 8
    dec     rcx
    jnz     .L_ab_scalar

.L_ab_next_k:
    add     rdx, r10            /* row_B_ptr += stride_B */
    inc     rsi
    cmp     rsi, r13
    jl      .L_ab_k

.L_ab_next_i:
    add     rax, r11            /* row_A_ptr += stride_A */
    add     rbp, r10            /* row_tmp_ptr += stride_tmp */
    inc     rdi
    cmp     rdi, rbx
    jl      .L_ab_i

    /* ---------- Phase 2: D = beta*D + alpha*(tmp*C) ---------- */
    /* Registers:
     * RBX = ni, R12 = nj, R14 = nl, R15 = D_base
     * R10 = stride_C (= stride_D), R11 = stride_tmp
     * [rsp] = tmp_base, [rsp+16] = C_base
     * YMM0 = alpha, YMM1 = beta
     * RAX = row_D_ptr, RDX = row_tmp_ptr, RDI = i
     * RCX = l_vec counter, R8 = nl4 (bound), R9 = l_vec_offset (not kept, compute from RCX)
     * RSI = C_row_ptr (running in j loop), R9 = tmp_ptr (running in j loop)
     * R13 = j counter
     */
    mov     r10, r14            /* nl */
    shl     r10, 3              /* r10 = stride_C = stride_D */
    mov     r11, r12
    shl     r11, 3              /* r11 = stride_tmp */

    mov     rbp, [rsp]          /* tmp_base */
    mov     rax, r15            /* row_D_ptr = D_base */
    mov     rdx, rbp            /* row_tmp_ptr = tmp_base */
    mov     rdi, 0              /* i = 0 */
.L_p2_i:
    /* Compute nl4 = nl/4 */
    mov     r8, r14
    shr     r8, 2               /* r8 = nl4 */
    /* l_vec loop */
    mov     rcx, 0              /* l_vec = 0 */
    test    r8, r8
    jz      .L_p2_l_rem
.L_p2_l_vec:
    /* D address: row_D_ptr + l_vec*32 */
    vmovupd ymm5, [rax + rcx*32]    /* load D vector */
    vmulpd  ymm5, ymm5, ymm1        /* ymm5 = beta * D */

    /* Initialize pointers for j loop */
    mov     r9, rdx             /* tmp_ptr = row_tmp_ptr */
    /* C_base + l_vec*32 */
    mov     rsi, [rsp + 16]     /* C_base */
    lea     rsi, [rsi + rcx*32] /* C_row_ptr = C_base + l_vec*32 */
    mov     r13, 0              /* j = 0 */
.L_p2_j:
    movsd   xmm6, [r9]          /* tmp_ij */
    mulsd   xmm6, xmm0          /* * alpha (xmm0 = scalar alpha) */
    vbroadcastsd ymm6, xmm6
    vmovupd ymm7, [rsi]         /* C vector */
    vmulpd  ymm7, ymm7, ymm6
    vaddpd  ymm5, ymm5, ymm7
    add     r9, 8               /* tmp_ptr += 8 */
    add     rsi, r10            /* C_row_ptr += stride_C */
    inc     r13
    cmp     r13, r12
    jl      .L_p2_j

    vmovupd [rax + rcx*32], ymm5    /* store D vector */

    inc     rcx
    cmp     rcx, r8
    jl      .L_p2_l_vec

    /* Remainder l loop (nl % 4 != 0) */
.L_p2_l_rem:
    mov     r13, r14            /* nl */
    and     r13, 3              /* rem = nl % 4 */
    test    r13, r13
    jz      .L_p2_next_i
    /* r8 = rem, r14 = l_rem counter, r9 = base offset = nl4*32 */
    mov     r8, r13             /* r8 = rem */
    mov     r9, rcx             /* r9 = nl4 (since rcx = nl4 after vector loop) */
    shl     r9, 5               /* r9 = nl4 * 32 = base offset for remainder */
    xor     r14, r14            /* l_rem = 0 */
.L_p2_l_rem_outer:
    /* D address for this l_rem: row_D_ptr + base_offset + l_rem*8 */
    lea     rsi, [rax + r9]     /* rsi = row_D_ptr + base_offset */
    lea     rsi, [rsi + r14*8]  /* rsi = D address */
    movsd   xmm5, [rsi]         /* D[i,l] */
    mulsd   xmm5, xmm1          /* * beta */

    /* C_ptr = C_base + base_offset + l_rem*8 */
    mov     rcx, [rsp + 16]     /* C_base */
    add     rcx, r9
    lea     rcx, [rcx + r14*8]  /* C_ptr for j=0 */
    mov     r9, rdx             /* tmp_ptr = row_tmp_ptr (reuse r9, base_offset not needed further) */
    mov     r13, 0              /* j = 0 */
.L_p2_j_rem:
    movsd   xmm6, [r9]          /* tmp_ij */
    mulsd   xmm6, xmm0          /* * alpha */
    mulsd   xmm6, [rcx]         /* * C[j,l] */
    addsd   xmm5, xmm6          /* acc += ... */
    add     r9, 8               /* tmp_ptr += 8 */
    add     rcx, r10            /* C_ptr += stride_C */
    inc     r13
    cmp     r13, r12
    jl      .L_p2_j_rem

    movsd   [rsi], xmm5         /* store D[i,l] */

    inc     r14
    cmp     r14, r8
    jl      .L_p2_l_rem_outer

.L_p2_next_i:
    add     rax, r10            /* row_D_ptr += stride_D */
    add     rdx, r11            /* row_tmp_ptr += stride_tmp */
    inc     rdi
    cmp     rdi, rbx
    jl      .L_p2_i

    /* ---------- Epilogue ---------- */
    add     rsp, 32             /* free saved pointers */
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

.size mm2, .-mm2
