.code64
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
    /* Registers setup:
     * RBX = ni, R12 = nj, R14 = nl, R15 = D_base
     * R10 = stride_C (= stride_D), R11 = stride_tmp
     * [rsp] = tmp_base, [rsp+16] = C_base
     * YMM0 = alpha, YMM1 = beta
     * Compute nl4 and rem once:
     */
    mov     r10, r14            /* nl */
    shl     r10, 3              /* r10 = stride_C = stride_D */
    mov     r11, r12
    shl     r11, 3              /* r11 = stride_tmp */

    mov     r8, r14             /* nl */
    shr     r8, 2               /* r8 = nl4 */
    mov     r9, r14
    and     r9, 3               /* r9 = rem = nl % 4 */

    /* Load constants into registers for phase 2 */
    mov     r13, [rsp + 16]     /* r13 = C_base */
    mov     r15, [rsp]          /* r15 = tmp_base (we'll use rbp for tmp_ptr, but keep tmp_base here if needed) */
    /* Actually we need D_base in a register. D_base is in r15 originally? Wait: r15 was D_base from prologue.
     * But we just overwrote r15 with tmp_base. So we need to preserve D_base.
     * Let's load D_base from stack? We have D_base at [rsp+24] originally, but we saved it in r15 before sub rsp.
     * We can reload D_base from the stack slot we saved? We didn't save D_base on stack after sub rsp.
     * We have r15 originally = D_base. We can keep D_base in another register.
     * Let's use r14 for D_base? But r14 is nl. We have nl4 and rem, so we don't need nl anymore.
     * We can move D_base to r14 before overwriting r15.
     */
    /* Fix: Before loading tmp_base into r15, save D_base to r14. */
    /* We'll adjust: after computing nl4 and rem, we can do:
     *   mov r14, r15   ; r14 = D_base
     *   mov r15, [rsp] ; r15 = tmp_base
     * But we also need C_base in a register. We have r13 free (was nk). So:
     *   mov r13, [rsp+16] ; C_base
     *   mov r14, r15      ; D_base
     *   mov r15, [rsp]    ; tmp_base
     * Then we can use r14 as D_base, r13 as C_base, r15 as tmp_base.
     * But we also need row_D_ptr and row_tmp_ptr. We'll initialize them from r14 and r15.
     * We'll use rbp as running tmp_ptr in loops.
     * We'll use r12 for nj, rbx for ni, r10 stride_C, r11 stride_tmp.
     * r8 = nl4, r9 = rem.
     * rdi = i, rax = row_D_ptr, rdx = row_tmp_ptr.
     * rcx = l_vec counter, rsi = C_row_ptr, rbp = tmp_ptr, r14? wait r14 is D_base now.
     * We need a register for j counter. We can use r15? But r15 is tmp_base. We can use r15 for j counter? But we need tmp_base for row_tmp_ptr initialization. We can initialize row_tmp_ptr from r15 once, then we don't need tmp_base. So we can use r15 as j counter.
     * But we also need tmp_base for row_tmp_ptr update each i? We update row_tmp_ptr by adding stride_tmp, so we don't need tmp_base after initial load. So we can use r15 as j counter.
     * However, we also need a register for tmp_ptr running in vector loop. We can use rbp for that.
     * Let's assign:
     *   r13 = C_base
     *   r14 = D_base
     *   r15 = j counter (and initially tmp_base, but after loading row_tmp_ptr we can reuse)
     *   rbp = tmp_ptr (running)
     *   r12 = nj
     *   rbx = ni
     *   r10 = stride_C
     *   r11 = stride_tmp
     *   r8 = nl4
     *   r9 = rem
     *   rax = row_D_ptr
     *   rdx = row_tmp_ptr
     *   rdi = i
     *   rcx = l_vec counter / D_addr
     *   rsi = C_row_ptr
     */
    mov     r13, [rsp + 16]     /* r13 = C_base */
    mov     r14, r15            /* r14 = D_base (r15 still holds D_base from prologue) */
    mov     r15, [rsp]          /* r15 = tmp_base */

    /* Initialize row pointers for i=0 */
    mov     rax, r14            /* row_D_ptr = D_base */
    mov     rdx, r15            /* row_tmp_ptr = tmp_base */
    mov     rdi, 0              /* i = 0 */

.L_p2_i:
    /* Vectorized l loop (over nl4) */
    mov     rcx, 0              /* l_vec = 0 */
    test    r8, r8
    jz      .L_p2_l_rem
.L_p2_l_vec:
    /* Load D vector and scale by beta */
    vmovupd ymm5, [rax + rcx*32]
    vmulpd  ymm5, ymm5, ymm1

    /* Initialize running pointers for j loop */
    mov     rbp, rdx            /* tmp_ptr = row_tmp_ptr */
    lea     rsi, [r13 + rcx*32] /* C_row_ptr = C_base + l_vec*32 */
    mov     r15, 0              /* j = 0 (use r15 as j counter) */
.L_p2_j_vec:
    movsd   xmm6, [rbp]         /* tmp_ij */
    mulsd   xmm6, xmm0          /* * alpha (scalar) */
    vbroadcastsd ymm6, xmm6
    vmovupd ymm7, [rsi]         /* C vector */
    vmulpd  ymm7, ymm7, ymm6
    vaddpd  ymm5, ymm5, ymm7
    add     rbp, 8              /* tmp_ptr += 8 */
    add     rsi, r10            /* C_row_ptr += stride_C */
    inc     r15
    cmp     r15, r12
    jl      .L_p2_j_vec

    vmovupd [rax + rcx*32], ymm5    /* store D vector */

    inc     rcx
    cmp     rcx, r8
    jl      .L_p2_l_vec

    /* Remainder l loop (nl % 4 != 0) */
.L_p2_l_rem:
    test    r9, r9
    jz      .L_p2_next_i
    xor     r14, r14            /* r14 = l_rem = 0 (reuse r14, D_base not needed anymore) */
.L_p2_l_rem_outer:
    lea     rcx, [rax + r8*32 + r14*8]   /* D_addr */
    movsd   xmm5, [rcx]
    mulsd   xmm5, xmm1                 /* * beta */

    lea     rsi, [r13 + r8*32 + r14*8]   /* C_ptr for j=0 */
    mov     rbp, rdx                     /* tmp_ptr = row_tmp_ptr */
    mov     r15, 0                       /* j = 0 */
.L_p2_j_rem:
    movsd   xmm6, [rbp]
    mulsd   xmm6, xmm0
    mulsd   xmm6, [rsi]
    addsd   xmm5, xmm6
    add     rbp, 8
    add     rsi, r10
    inc     r15
    cmp     r15, r12
    jl      .L_p2_j_rem

    movsd   [rcx], xmm5

    inc     r14
    cmp     r14, r9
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
