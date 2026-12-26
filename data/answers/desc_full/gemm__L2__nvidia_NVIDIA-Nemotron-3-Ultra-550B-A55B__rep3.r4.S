/*
 * GEMM: C = alpha * A * B + beta * C
 * A: ni x nk (row-major), B: nk x nj (row-major), C: ni x nj (row-major)
 * x86-64 AVX2 implementation with 4x4 register blocking.
 * System V AMD64 ABI.
 */
.section .text
.global gemm
.type gemm, @function
.align 32

gemm:
    /* 
     * Arguments:
     * RDI = ni, RSI = nj, RDX = nk
     * XMM0 = alpha, XMM1 = beta
     * RCX = C, R8 = A, R9 = B
     */

    /* Prologue: Save callee-saved registers FIRST, then setup stack frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $120, %rsp            /* 16-byte aligned stack, space for locals */

    /* Now save arguments to callee-saved registers (original values already saved) */
    movq    %rdi, %r15            /* R15 = ni */
    movq    %rsi, %r13            /* R13 = nj (ldc, ldb) */
    movq    %rdx, %r14            /* R14 = nk (lda) */
    movq    %rcx, %r12            /* R12 = C_base */
    movq    %r8,  %rbx            /* RBX = A_base */
    movq    %r9,  -48(%rbp)       /* Stack: B_base */

    /* Broadcast alpha and beta to YMM and store on stack */
    vbroadcastsd    %xmm0, %ymm0
    vmovupd         %ymm0, -80(%rbp)        /* Alpha_vec (32 bytes) at -80..-49 */
    vbroadcastsd    %xmm1, %ymm0
    vmovupd         %ymm0, -112(%rbp)       /* Beta_vec (32 bytes) at -112..-81 */

    /* Main Loop over J (columns of C/B), step 4 */
    xorq    %r10, %r10            /* R10 = j_block */
.L_loop_j:
    cmpq    %r13, %r10            /* j_block < nj? */
    jge     .L_epilogue           /* All columns done */

    /* Check if full 4-column block fits */
    leaq    4(%r10), %rax
    cmpq    %r13, %rax
    jg      .L_cleanup_j_outer    /* Remainder columns < 4 */

    /* Loop over I (rows of C/A), step 4 */
    xorq    %r11, %r11            /* R11 = i_block */
.L_loop_i:
    cmpq    %r15, %r11            /* i_block < ni? */
    jge     .L_next_j             /* Next j_block */

    /* Check if full 4-row block fits */
    leaq    4(%r11), %rax
    cmpq    %r15, %rax
    jg      .L_cleanup_i          /* Remainder rows < 4 */

    /* ========== 4x4 KERNEL (i_block in R11, j_block in R10) ========== */
    /* Compute pointers:
     * C_ptr = C_base + (i_block*nj + j_block)*8
     * A_ptr = A_base + i_block*nk*8 (row i_block)
     * B_ptr = B_base + j_block*8
     */
    movq    %r11, %rax
    imulq   %r13, %rax            /* i_block * nj */
    addq    %r10, %rax            /* + j_block */
    leaq    (%r12,%rax,8), %rsi   /* RSI = C_ptr */

    movq    %r11, %rax
    imulq   %r14, %rax            /* i_block * nk */
    leaq    (%rbx,%rax,8), %rdi   /* RDI = A_ptr (row 0) */

    movq    -48(%rbp), %rdx       /* B_base */
    leaq    (%rdx,%r10,8), %rdx   /* RDX = B_ptr */

    /* --- 4x4 Micro-kernel --- */
    /* Registers:
     * YMM0-YMM3: Accumulators for 4 rows of C (4 cols each)
     * YMM4: Alpha/Beta vector
     * YMM5: Temporary for Alpha * A_ik
     * YMM6: B_vec (4 doubles from B)
     * RCX: k counter
     * R10: k_nj (k * nj) accumulator
     * R8, R9, RAX: Row pointers for A (rows 1,2,3)
     */

    /* Load Beta and scale initial C */
    vmovupd -112(%rbp), %ymm4     /* YMM4 = Beta_vec */
    vmovupd (%rsi), %ymm0         /* Row 0 */
    vmovupd (%rsi,%r13,8), %ymm1  /* Row 1 */
    leaq    (%r13,%r13), %rax     /* 2*nj */
    vmovupd (%rsi,%rax,8), %ymm2  /* Row 2 */
    leaq    (%rax,%r13), %rax     /* 3*nj */
    vmovupd (%rsi,%rax,8), %ymm3  /* Row 3 */

    vmulpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm3, %ymm3

    /* Load Alpha */
    vmovupd -80(%rbp), %ymm4      /* YMM4 = Alpha_vec */

    /* Setup row pointers for A */
    leaq    (%rdi,%r14,8), %r8    /* Row 1 = Row 0 + nk*8 */
    leaq    (%r8,%r14,8), %r9     /* Row 2 */
    leaq    (%r9,%r14,8), %rax    /* Row 3 */

    /* Save j_block (R10) to stack (at -40, not overlapping Alpha_vec) */
    movq    %r10, -40(%rbp)

    /* K-loop */
    xorq    %rcx, %rcx            /* k = 0 */
    xorq    %r10, %r10            /* k_nj = 0 */
.L_kernel_k_loop:
    /* Load B_vec: B[k, j_block..j_block+3] at B_ptr + k*nj*8 */
    vmovupd (%rdx,%r10,8), %ymm6

    /* Row 0: A[i_block+0, k] at A_ptr + k*8 */
    vmovsd  (%rdi,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vfmadd231pd %ymm5, %ymm6, %ymm0

    /* Row 1: A[i_block+1, k] */
    vmovsd  (%r8,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vfmadd231pd %ymm5, %ymm6, %ymm1

    /* Row 2: A[i_block+2, k] */
    vmovsd  (%r9,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vfmadd231pd %ymm5, %ymm6, %ymm2

    /* Row 3: A[i_block+3, k] */
    vmovsd  (%rax,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vfmadd231pd %ymm5, %ymm6, %ymm3

    incq    %rcx
    addq    %r13, %r10            /* k_nj += nj */
    cmpq    %r14, %rcx            /* k < nk? */
    jne     .L_kernel_k_loop

    /* Restore j_block */
    movq    -40(%rbp), %r10

    /* Store Results */
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, (%rsi,%r13,8)
    leaq    (%r13,%r13), %rax     /* 2*nj */
    vmovupd %ymm2, (%rsi,%rax,8)
    leaq    (%rax,%r13), %rax     /* 3*nj */
    vmovupd %ymm3, (%rsi,%rax,8)

    /* End of 4x4 Kernel */
    addq    $4, %r11              /* i_block += 4 */
    jmp     .L_loop_i

.L_cleanup_i:
    /* Handle remainder rows (Mr x 4) for current full 4-column block */
    /* Mr = ni - i_block (1..3) */
    movq    %r15, %rax
    subq    %r11, %rax
    movq    %rax, %r8             /* Mr */
    movq    $4, %r9               /* Nr = 4 */

    /* Compute pointers */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%r12,%rax,8), %rsi   /* C_ptr */
    movq    %r11, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rdi   /* A_ptr */
    movq    -48(%rbp), %rdx
    leaq    (%rdx,%r10,8), %rdx   /* B_ptr */

    /* Save j_block (R10) to stack and set return address */
    movq    %r10, -40(%rbp)
    leaq    .L_ret_cleanup_i(%rip), %r11
    jmp     .L_scalar_kernel_entry
.L_ret_cleanup_i:
    movq    -40(%rbp), %r10       /* Restore j_block */
    jmp     .L_next_j

.L_next_j:
    addq    $4, %r10              /* j_block += 4 */
    jmp     .L_loop_j

.L_cleanup_j_outer:
    /* Handle remainder columns (1..3) for all row blocks */
    xorq    %r11, %r11            /* i_block = 0 */
.L_cleanup_j_row_loop:
    cmpq    %r15, %r11
    jge     .L_epilogue

    /* Mr = min(4, ni - i_block) */
    movq    %r15, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jle     1f
    movq    $4, %rax
1:
    movq    %rax, %r8             /* Mr */

    /* Nr = nj - j_block */
    movq    %r13, %rax
    subq    %r10, %rax
    movq    %rax, %r9             /* Nr */

    /* Compute pointers */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%r12,%rax,8), %rsi   /* C_ptr */
    movq    %r11, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rdi   /* A_ptr */
    movq    -48(%rbp), %rdx
    leaq    (%rdx,%r10,8), %rdx   /* B_ptr */

    /* Save i_block (R11) and j_block (R10) to stack, set return address */
    movq    %r11, -40(%rbp)       /* Save i_block */
    movq    %r10, -32(%rbp)       /* Save j_block */
    leaq    .L_ret_cleanup_j_row(%rip), %r11
    jmp     .L_scalar_kernel_entry
.L_ret_cleanup_j_row:
    movq    -40(%rbp), %r11       /* Restore i_block */
    movq    -32(%rbp), %r10       /* Restore j_block */
    addq    $4, %r11
    jmp     .L_cleanup_j_row_loop

/* ========== SCALAR MICRO-KERNEL (Mr x Nr) ========== */
/* Inputs (caller-saved unless noted):
 * RSI = C_ptr (Mr rows, Nr cols, row stride nj*8)
 * RDI = A_ptr (Mr rows, nk cols, row stride nk*8)
 * RDX = B_ptr (nk rows, Nr cols, row stride nj*8)
 * R8  = Mr (rows)
 * R9  = Nr (cols)
 * R13 = nj (callee-saved)
 * R14 = nk (callee-saved)
 * R11 = return address (saved/restored via stack)
 * Stack: Alpha_vec (-80), Beta_vec (-112)
 * Clobbers: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11, XMM0-XMM5
 */
.align 16
.L_scalar_kernel_entry:
    pushq   %r11                 /* Save return address */

    movq    %r14, %rcx            /* RCX = nk (k limit) */
    vmovsd  -112(%rbp), %xmm4     /* Beta (scalar) */
    vmovsd  -80(%rbp), %xmm5      /* Alpha (scalar) */

    /* Beta scaling: C = Beta * C */
    xorq    %r10, %r10            /* i = 0 */
.L_sk_beta_i:
    cmpq    %r8, %r10             /* i < Mr? */
    jge     .L_sk_beta_done
    xorq    %r11, %r11            /* j = 0 */
.L_sk_beta_j:
    cmpq    %r9, %r11             /* j < Nr? */
    jge     .L_sk_beta_i_next
    /* C_ij address: C_ptr + (i*nj + j)*8 */
    movq    %r10, %rax
    imulq   %r13, %rax            /* i * nj */
    addq    %r11, %rax            /* + j */
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %r11
    jmp     .L_sk_beta_j
.L_sk_beta_i_next:
    incq    %r10
    jmp     .L_sk_beta_i
.L_sk_beta_done:

    /* Accumulation: C += Alpha * A * B */
    xorq    %rcx, %rcx            /* k = 0 */
.L_sk_k_loop:
    cmpq    %r14, %rcx            /* k < nk? */
    jge     .L_sk_done
    xorq    %r10, %r10            /* i = 0 */
.L_sk_i_loop:
    cmpq    %r8, %r10             /* i < Mr? */
    jge     .L_sk_k_next
    /* Load A_ik and compute Alpha * A_ik -> XMM0 */
    movq    %r10, %rax
    imulq   %r14, %rax            /* i * nk */
    addq    %rcx, %rax            /* + k */
    vmovsd  (%rdi,%rax,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0   /* XMM0 = Alpha * A_ik */

    xorq    %r11, %r11            /* j = 0 */
.L_sk_j_loop:
    cmpq    %r9, %r11             /* j < Nr? */
    jge     .L_sk_i_next
    /* Load B_kj */
    movq    %rcx, %rax
    imulq   %r13, %rax            /* k * nj */
    addq    %r11, %rax            /* + j */
    vmovsd  (%rdx,%rax,8), %xmm1  /* B_kj */

    /* Load C_ij */
    movq    %r10, %rax
    imulq   %r13, %rax            /* i * nj */
    addq    %r11, %rax            /* + j */
    vmovsd  (%rsi,%rax,8), %xmm2  /* C_ij */

    /* FMA: C_ij += (Alpha * A_ik) * B_kj */
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)

    incq    %r11
    jmp     .L_sk_j_loop
.L_sk_i_next:
    incq    %r10
    jmp     .L_sk_i_loop
.L_sk_k_next:
    incq    %rcx
    jmp     .L_sk_k_loop
.L_sk_done:
    popq    %r11                 /* Restore return address */
    jmp     *%r11

.L_epilogue:
    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
