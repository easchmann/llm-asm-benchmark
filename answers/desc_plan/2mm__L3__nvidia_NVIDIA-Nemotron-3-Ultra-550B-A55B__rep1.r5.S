.code64
.text
.global mm2
.type mm2, @function

mm2:
    /* ---------- Prologue & Argument Loading ---------- */
    /* Integer args: RDI=ni, RSI=nj, RDX=nk, RCX=nl
     * FP args:      XMM0=alpha, XMM1=beta
     * Pointer args: R8=tmp, R9=A
     * Stack args:   [RSP+8]=B, [RSP+16]=C, [RSP+24]=D
     */
    movq    8(%rsp), %r10       /* B */
    movq    16(%rsp), %r11      /* C */
    movq    24(%rsp), %r15      /* D_base (keep in callee-saved R15) */

    pushq   %rbx                /* Save callee-saved registers */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15                /* Push R15 (D_base) to keep it safe, though we keep using it */

    movq    %rdi, %rbx          /* ni */
    movq    %rsi, %r12          /* nj */
    movq    %rdx, %r13          /* nk */
    movq    %rcx, %r14          /* nl */
    /* R15 = D_base */

    /* Allocate stack space for tmp_base, A_base, C_base (24 bytes, keeps 16-byte alignment) */
    subq    $24, %rsp
    movq    %r8, (%rsp)         /* tmp_base */
    movq    %r9, 8(%rsp)        /* A_base */
    movq    %r11, 16(%rsp)      /* C_base */

    /* Broadcast constants */
    vbroadcastsd  %xmm0, %ymm0  /* ymm0 = alpha (vector) */
    vbroadcastsd  %xmm1, %ymm1  /* ymm1 = beta  (vector) */
    vxorpd        %ymm2, %ymm2, %ymm2  /* ymm2 = zero */

    /* Precompute strides for Phase 1 */
    movq    %r13, %r8           /* nk */
    shlq    $3, %r8             /* r8 = stride_A = nk*8 */
    movq    %r12, %r9           /* nj */
    shlq    $3, %r9             /* r9 = stride_B = stride_tmp = nj*8 */

    /* ---------- Phase 1a: Zero tmp (ni x nj) ---------- */
    movq    (%rsp), %rax        /* row_tmp_ptr = tmp_base */
    xorq    %rdi, %rdi          /* i = 0 */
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
    /* rdx points to remainder start */
.L_zero_scalar:
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_zero_scalar
.L_zero_next_i:
    addq    %r9, %rax           /* row_tmp_ptr += stride_tmp */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_zero_i

    /* ---------- Phase 1b: tmp = A * B ---------- */
    /* Registers:
     * %rbx=ni, %r12=nj, %r13=nk, %r14=nl, %r15=D_base
     * (%rsp)=tmp_base, 8(%rsp)=A_base, %r10=B_base
     * %r8=stride_A, %r9=stride_B=stride_tmp
     * %rbp=row_tmp_ptr (callee-saved, free to use)
     * %rax=row_A_ptr, %rdi=i, %rsi=k, %rcx=j_vec, %rdx=row_B_ptr
     * %r8,%r9 used as running pointers in j_vec loop (clobber strides, recompute later)
     */
    movq    8(%rsp), %rax       /* row_A_ptr = A_base */
    movq    (%rsp), %rbp        /* row_tmp_ptr = tmp_base */
    xorq    %rdi, %rdi          /* i = 0 */
.L_ab_i:
    movq    %r10, %rdx          /* row_B_ptr = B_base */
    xorq    %rsi, %rsi          /* k = 0 */
.L_ab_k:
    /* Load A[i,k] and broadcast */
    movsd   (%rax,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Vectorized j loop (4 doubles per iteration) */
    movq    %r12, %rcx
    shrq    $2, %rcx            /* nj4 */
    testq   %rcx, %rcx
    jz      .L_ab_rem
    movq    %rdx, %r8           /* running B pointer */
    movq    %rbp, %r9           /* running tmp pointer */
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

    /* Remainder j loop (scalar) */
.L_ab_rem:
    movq    %r12, %rcx
    andq    $3, %rcx            /* nj % 4 */
    testq   %rcx, %rcx
    jz      .L_ab_next_k
    /* %r8, %r9 at remainder start */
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
    addq    %r9, %rdx           /* row_B_ptr += stride_B */
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_ab_k

.L_ab_next_i:
    addq    %r8, %rax           /* row_A_ptr += stride_A */
    addq    %r9, %rbp           /* row_tmp_ptr += stride_tmp */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_ab_i

    /* ---------- Phase 2: D = beta*D + alpha*(tmp*C) ---------- */
    /* Recompute strides (r8, r9 were clobbered) */
    movq    %r14, %r10          /* nl */
    shlq    $3, %r10            /* r10 = stride_C = stride_D = nl*8 */
    movq    %r12, %r9
    shlq    $3, %r9             /* r9 = stride_tmp = nj*8 */

    /* Compute nl4 = nl/4, rem = nl%4, and nl4*32 bound */
    movq    %r14, %r8
    shrq    $2, %r8             /* r8 = nl4 */
    movq    %r14, %r14
    andq    $3, %r14            /* r14 = rem */
    movq    %r8, %r13
    shlq    $5, %r13            /* r13 = nl4 * 32 (byte bound for vector loop) */

    /* Initialize row pointers for i=0 */
    movq    %r15, %rax          /* row_D_ptr = D_base */
    movq    (%rsp), %rdx        /* row_tmp_ptr = tmp_base */
    xorq    %rdi, %rdi          /* i = 0 */

.L_phase2_i:
    /* Reload C_base from stack (may have been used as scratch in remainder) */
    movq    16(%rsp), %r11      /* C_base */

    /* Vector loop over l_vec (offset in r8, 0 .. nl4*32-1 step 32) */
    xorq    %r8, %r8            /* l_vec_offset = 0 */
    cmpq    %r13, %r8
    jge     .L_phase2_rem       /* Skip if nl4 == 0 */

.L_phase2_l_vec:
    /* D_addr = row_D_ptr + l_vec_offset */
    leaq    (%rax,%r8), %rsi
    vmovupd (%rsi), %ymm5       /* Load D vector */
    vmulpd  %ymm1, %ymm5, %ymm5 /* ymm5 = beta * D */

    /* C_row_ptr = C_base + l_vec_offset */
    leaq    (%r11,%r8), %rsi
    /* tmp_ptr = row_tmp_ptr */
    movq    %rdx, %rbp

    /* Inner loop over j */
    movq    %r12, %rcx          /* j counter = nj */
.L_phase2_j:
    movsd   (%rbp), %xmm3       /* tmp[i,j] */
    mulsd   %xmm0, %xmm3        /* * alpha */
    vbroadcastsd %xmm3, %ymm6   /* Broadcast alpha*tmp_ij */
    vmovupd (%rsi), %ymm7       /* Load C vector */
    vmulpd  %ymm6, %ymm7, %ymm7 /* (alpha*tmp_ij) * C_vec */
    vaddpd  %ymm7, %ymm5, %ymm5 /* Accumulate */

    addq    $8, %rbp            /* tmp_ptr += 8 */
    addq    %r10, %rsi          /* C_row_ptr += stride_C */
    decq    %rcx
    jnz     .L_phase2_j

    /* Store result */
    leaq    (%rax,%r8), %rsi
    vmovupd %ymm5, (%rsi)

    /* Next l_vec */
    addq    $32, %r8
    cmpq    %r13, %r8
    jl      .L_phase2_l_vec

    /* Remainder loop over l_rem (scalar) */
.L_phase2_rem:
    testq   %r14, %r14
    jz      .L_phase2_next_i

    /* rem_D_base = row_D_ptr + nl4*32 */
    leaq    (%rax,%r13), %rsi   /* rsi = rem_D_base */
    /* rem_C_base = C_base + nl4*32 */
    movq    16(%rsp), %r8
    addq    %r13, %r8           /* r8 = rem_C_base */

    xorq    %rcx, %rcx          /* l_rem = 0 */
.L_phase2_l_rem:
    /* Load D[i, l_rem] and scale by beta */
    movsd   (%rsi,%rcx,8), %xmm5
    mulsd   %xmm1, %xmm5        /* xmm5 = beta * D */

    /* tmp_ptr = row_tmp_ptr */
    movq    %rdx, %rbp
    /* C_ptr = rem_C_base + l_rem*8 */
    leaq    (%r8,%rcx,8), %r11  /* r11 = C_ptr for j=0 */

    /* Inner loop over j (scalar) */
    movq    %r12, %r9           /* j counter = nj (clobber stride_tmp) */
.L_phase2_j_rem:
    movsd   (%rbp), %xmm3       /* tmp_ij */
    mulsd   %xmm0, %xmm3        /* * alpha */
    movsd   (%r11), %xmm4       /* C[j, l_rem] */
    mulsd   %xmm3, %xmm4        /* alpha * tmp_ij * C */
    addsd   %xmm4, %xmm5        /* Accumulate */

    addq    $8, %rbp            /* tmp_ptr += 8 */
    addq    %r10, %r11          /* C_ptr += stride_C */
    decq    %r9
    jnz     .L_phase2_j_rem

    /* Store D[i, l_rem] */
    movsd   %xmm5, (%rsi,%rcx,8)

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .L_phase2_l_rem

    /* Restore stride_tmp in r9 for next i iteration */
    movq    %r12, %r9
    shlq    $3, %r9

.L_phase2_next_i:
    addq    %r10, %rax          /* row_D_ptr += stride_D */
    addq    %r9, %rdx           /* row_tmp_ptr += stride_tmp */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_phase2_i

    /* ---------- Epilogue ---------- */
    addq    $24, %rsp           /* Free local stack space */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
