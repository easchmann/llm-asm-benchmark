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
    movq    8(%rsp), %r10       /* B */
    movq    16(%rsp), %r11      /* C */
    movq    24(%rsp), %rax      /* D */

    pushq   %rbx                /* save callee-saved registers */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* ni */
    movq    %rsi, %r12          /* nj */
    movq    %rdx, %r13          /* nk */
    movq    %rcx, %r14          /* nl */
    movq    %rax, %r15          /* D_base */

    subq    $32, %rsp           /* space for tmp_base, B_base, C_base */
    movq    %r8, (%rsp)         /* tmp_base */
    movq    %r10, 8(%rsp)       /* B_base */
    movq    %r11, 16(%rsp)      /* C_base */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0  /* alpha */
    vbroadcastsd  %xmm1, %ymm1  /* beta */

    /* Precompute strides for phase 1 */
    movq    %r12, %r10          /* nj */
    shlq    $3, %r10            /* r10 = stride_tmp = stride_B = nj*8 */
    movq    %r13, %r11          /* nk */
    shlq    $3, %r11            /* r11 = stride_A = nk*8 */

    /* ---------- Phase 1a: Zero tmp (ni x nj) ---------- */
    vxorpd  %ymm2, %ymm2, %ymm2 /* zero vector */
    movq    0(%rsp), %rax       /* row_tmp_ptr = tmp_base */
    movq    $0, %rdi            /* i = 0 */
.L_zero_i:
    movq    %r12, %rcx          /* nj */
    shrq    $2, %rcx            /* nj4 = nj/4 */
    testq   %rcx, %rcx
    jz      .L_zero_rem
    movq    %rax, %rdx          /* ptr = row_tmp_ptr */
.L_zero_vec:
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .L_zero_vec
.L_zero_rem:
    movq    %r12, %rcx
    andq    $3, %rcx            /* nj % 4 */
    testq   %rcx, %rcx
    jz      .L_zero_next_i
    /* rdx already points to remainder start */
.L_zero_scalar:
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_zero_scalar
.L_zero_next_i:
    addq    %r10, %rax          /* row_tmp_ptr += stride_tmp */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_zero_i

    /* ---------- Phase 1b: tmp = A * B ---------- */
    /* Registers:
     * %r8  = tmp_base (saved on stack), %r9 = A_base
     * %r10 = stride_tmp (=stride_B), %r11 = stride_A
     * %rbx = ni, %r12 = nj, %r13 = nk
     * 8(%rsp) = B_base
     * %rbp = row_tmp_ptr (callee-saved, saved on stack)
     * %rax = row_A_ptr, %rdi = i, %rsi = k, %rcx = j_vec, %rdx = row_B_ptr
     * %r8,%r9 used as running pointers in j_vec loop (overwritten, ok)
     */
    movq    %r9, %rax           /* row_A_ptr = A_base */
    movq    0(%rsp), %rbp       /* row_tmp_ptr = tmp_base */
    movq    $0, %rdi            /* i = 0 */
.L_ab_i:
    /* row_A_ptr and row_tmp_ptr set for this i */
    movq    8(%rsp), %rdx       /* row_B_ptr = B_base */
    movq    $0, %rsi            /* k = 0 */
.L_ab_k:
    /* Load A[i,k] and broadcast */
    movsd   (%rax,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Vectorized j loop */
    movq    %r12, %rcx
    shrq    $2, %rcx            /* nj4 */
    testq   %rcx, %rcx
    jz      .L_ab_rem
    movq    %rdx, %r8           /* %r8 = running B pointer */
    movq    %rbp, %r9           /* %r9 = running tmp pointer */
.L_ab_j_vec:
    vmovupd (%r8), %ymm3        /* B vector */
    vmovupd (%r9), %ymm4        /* tmp vector */
    vmulpd  %ymm3, %ymm2, %ymm3 /* B * a_ik */
    vaddpd  %ymm4, %ymm3, %ymm4 /* tmp += ... */
    vmovupd %ymm4, (%r9)        /* store tmp */
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jnz     .L_ab_j_vec

    /* Remainder j loop */
.L_ab_rem:
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_ab_next_k
    /* %r8, %r9 already at remainder start */
.L_ab_scalar:
    movsd   (%r8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r9), %xmm3
    movsd   %xmm3, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .L_ab_scalar

.L_ab_next_k:
    addq    %r10, %rdx          /* row_B_ptr += stride_B */
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_ab_k

.L_ab_next_i:
    addq    %r11, %rax          /* row_A_ptr += stride_A */
    addq    %r10, %rbp          /* row_tmp_ptr += stride_tmp */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_ab_i

    /* ---------- Phase 2: D = beta*D + alpha*(tmp*C) ---------- */
    /* Registers setup:
     * %rbx = ni, %r12 = nj, %r14 = nl, %r15 = D_base
     * %r10 = stride_C (= stride_D), %r11 = stride_tmp
     * (%rsp) = tmp_base, 16(%rsp) = C_base
     * %ymm0 = alpha, %ymm1 = beta
     * Compute nl4 and rem once:
     */
    movq    %r14, %r10          /* nl */
    shlq    $3, %r10            /* %r10 = stride_C = stride_D */
    movq    %r12, %r11
    shlq    $3, %r11            /* %r11 = stride_tmp */

    movq    %r14, %r8           /* nl */
    shrq    $2, %r8             /* %r8 = nl4 */
    movq    %r14, %r9
    andq    $3, %r9             /* %r9 = rem = nl % 4 */

    /* Load constants into registers for phase 2 */
    movq    16(%rsp), %r13      /* %r13 = C_base */
    movq    %r15, %r14          /* %r14 = D_base (from prologue) */
    movq    (%rsp), %r15        /* %r15 = tmp_base */

    /* Initialize row pointers for i=0 */
    movq    %r14, %rax          /* row_D_ptr = D_base */
    movq    %r15, %rdx          /* row_tmp_ptr = tmp_base */
    movq    $0, %rdi            /* i = 0 */

.L_p2_i:
    /* Vectorized l loop (over nl4) using byte offset in %rcx */
    movq    $0, %rcx            /* l_vec_offset = 0 */
    testq   %r8, %r8
    jz      .L_p2_l_rem
    /* Compute total vector bytes for bound check */
    movq    %r8, %r15           /* temporarily use %r15 for nl4*32 */
    shlq    $5, %r15            /* %r15 = nl4 * 32 */
.L_p2_l_vec:
    /* Load D vector and scale by beta */
    vmovupd (%rax,%rcx), %ymm5
    vmulpd  %ymm5, %ymm1, %ymm5

    /* Initialize running pointers for j loop */
    movq    %rdx, %rbp          /* tmp_ptr = row_tmp_ptr */
    leaq    (%r13,%rcx), %rsi   /* C_row_ptr = C_base + l_vec_offset */
    movq    $0, %r15            /* j = 0 (reuse %r15 as j counter) */
.L_p2_j_vec:
    movsd   (%rbp), %xmm6       /* tmp_ij */
    mulsd   %xmm0, %xmm6        /* * alpha (scalar) */
    vbroadcastsd %xmm6, %ymm6
    vmovupd (%rsi), %ymm7       /* C vector */
    vmulpd  %ymm7, %ymm6, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm5
    addq    $8, %rbp            /* tmp_ptr += 8 */
    addq    %r10, %rsi          /* C_row_ptr += stride_C */
    incq    %r15
    cmpq    %r12, %r15
    jl      .L_p2_j_vec

    vmovupd %ymm5, (%rax,%rcx)  /* store D vector */

    addq    $32, %rcx
    cmpq    %r15, %rcx          /* compare with nl4*32 (in %r15) */
    jl      .L_p2_l_vec

    /* Remainder l loop (nl % 4 != 0) */
.L_p2_l_rem:
    testq   %r9, %r9
    jz      .L_p2_next_i
    xorq    %r14, %r14          /* %r14 = l_rem = 0 (reuse %r14) */
.L_p2_l_rem_outer:
    leaq    (%rax,%r15,%r14,8), %rcx   /* D_addr = row_D_ptr + nl4*32 + l_rem*8 */
    movsd   (%rcx), %xmm5
    mulsd   %xmm1, %xmm5                 /* * beta */

    leaq    (%r13,%r15,%r14,8), %rsi     /* C_ptr for j=0 */
    movq    %rdx, %rbp                     /* tmp_ptr = row_tmp_ptr */
    movq    $0, %r15                       /* j = 0 (reuse %r15) */
.L_p2_j_rem:
    movsd   (%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    mulsd   (%rsi), %xmm6
    addsd   %xmm6, %xmm5
    addq    $8, %rbp
    addq    %r10, %rsi
    incq    %r15
    cmpq    %r12, %r15
    jl      .L_p2_j_rem

    movsd   %xmm5, (%rcx)

    incq    %r14
    cmpq    %r9, %r14
    jl      .L_p2_l_rem_outer

.L_p2_next_i:
    addq    %r10, %rax          /* row_D_ptr += stride_D */
    addq    %r11, %rdx          /* row_tmp_ptr += stride_tmp */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_p2_i

    /* ---------- Epilogue ---------- */
    addq    $32, %rsp           /* free saved pointers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
