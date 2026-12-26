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

    /* Prologue: Save callee-saved registers, setup stack frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $160, %rsp            /* Align stack to 32 bytes (48 pushed + 160 = 208 % 32 == 0) */

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r15            /* R15 = ni */
    movq    %rsi, %r13            /* R13 = nj (ldc, ldb) */
    movq    %rdx, %r14            /* R14 = nk (lda) */
    movq    %rcx, %r12            /* R12 = C_base */
    movq    %r8,  %rbx            /* RBX = A_base */
    movq    %r9,  %rbp            /* RBP = B_base */

    /* Broadcast alpha and beta to YMM and store on stack for easy access */
    vbroadcastsd    %xmm0, %ymm0
    vmovupd         %ymm0, -80(%rbp)       /* Alpha_vec */
    vbroadcastsd    %xmm1, %ymm0
    vmovupd         %ymm0, -112(%rbp)      /* Beta_vec */

    /* Main Loop over J (columns of C/B), step 4 */
    xorq    %r10, %r10            /* R10 = j_block */
.L_loop_j:
    cmpq    %r13, %r10            /* j_block < nj? */
    jge     .L_cleanup_j          /* Jump to remainder columns */

    /* Check if full 4-column block fits */
    leaq    4(%r10), %rax
    cmpq    %r13, %rax
    jg      .L_cleanup_j          /* Remainder < 4, handle later */

    /* Loop over I (rows of C/A), step 4 */
    xorq    %r11, %r11            /* R11 = i_block */
.L_loop_i:
    cmpq    %r15, %r11            /* i_block < ni? */
    jge     .L_next_j             /* Next j_block */

    /* Check if full 4-row block fits */
    leaq    4(%r11), %rax
    cmpq    %r15, %rax
    jg      .L_cleanup_i          /* Remainder rows < 4, handle with scalar */

    /* ========== 4x4 KERNEL (i_block in R11, j_block in R10) ========== */
    /* Compute pointers:
     * C_ptr = C_base + i_block*nj*8 + j_block*8
     * A_ptr = A_base + i_block*nk*8 (points to row i_block)
     * B_ptr = B_base + j_block*8   (points to col j_block in row 0)
     */
    movq    %r11, %rax
    imulq   %r13, %rax            /* i_block * nj */
    addq    %r10, %rax            /* + j_block */
    leaq    (%r12,%rax,8), %rsi   /* RSI = C_ptr */

    movq    %r11, %rax
    imulq   %r14, %rax            /* i_block * nk */
    leaq    (%rbx,%rax,8), %rdi   /* RDI = A_ptr (row i_block) */

    leaq    (%rbp,%r10,8), %rdx   /* RDX = B_ptr (col j_block) */

    /* --- 4x4 Micro-kernel --- */
    /* Registers:
     * YMM0-YMM3: Accumulators for 4 rows of C (4 cols each)
     * YMM4: Alpha (broadcast)
     * YMM5: Temporary for Alpha * A_ik
     * YMM6: B_vec (4 doubles from B)
     * RCX: k counter
     */

    /* Load Beta and scale initial C */
    vmovupd -112(%rbp), %ymm4     /* YMM4 = Beta_vec */
    vmovupd (%rsi), %ymm0         /* Row 0 */
    vmovupd (%rsi,%r13,8), %ymm1  /* Row 1 */
    vmovupd (%rsi,%r13,8,2), %ymm2 /* Row 2 */
    vmovupd (%rsi,%r13,8,4), %ymm3 /* Row 3 (using scale 4 for 3*8=24? No, 3*8=24. Use base+index*scale) */
    /* Correct addressing for rows: stride = nj*8 = r13*8 */
    vmovupd (%rsi), %ymm0
    vmovupd (%rsi,%r13,8), %ymm1
    leaq    (%r13,%r13), %rax     /* 2*nj */
    vmovupd (%rsi,%rax,8), %ymm2
    leaq    (%rax,%r13), %rax     /* 3*nj */
    vmovupd (%rsi,%rax,8), %ymm3

    vmulpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm3, %ymm3

    /* Load Alpha */
    vmovupd -80(%rbp), %ymm4      /* YMM4 = Alpha_vec */

    /* K-loop */
    xorq    %rcx, %rcx            /* k = 0 */
.L_kernel_k_loop:
    /* Load B_vec: B[k, j_block..j_block+3] at B_ptr + k*nj*8 */
    vmovupd (%rdx,%rcx,%r13,8), %ymm6

    /* Row 0: A[i_block+0, k] at A_ptr + k*8 */
    vmovsd  (%rdi,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vfmadd231pd %ymm5, %ymm6, %ymm0

    /* Row 1: A[i_block+1, k] at A_ptr + nk*8 + k*8 */
    vmovsd  (%rdi,%r14,8,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vfmadd231pd %ymm5, %ymm6, %ymm1

    /* Row 2: A[i_block+2, k] at A_ptr + 2*nk*8 + k*8 */
    leaq    (%r14,%r14), %rax     /* 2*nk */
    vmovsd  (%rdi,%rax,8,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vfmadd231pd %ymm5, %ymm6, %ymm2

    /* Row 3: A[i_block+3, k] at A_ptr + 3*nk*8 + k*8 */
    leaq    (%rax,%r14), %rax     /* 3*nk */
    vmovsd  (%rdi,%rax,8,%rcx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vfmadd231pd %ymm5, %ymm6, %ymm3

    incq    %rcx
    cmpq    %r14, %rcx            /* k < nk? */
    jne     .L_kernel_k_loop

    /* Store Results */
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, (%rsi,%r13,8)
    vmovupd %ymm2, (%rsi,%rax,8)  /* rax still 3*nj? No, rax modified. Recompute or save. */
    /* Recompute 2*nj, 3*nj for store */
    leaq    (%r13,%r13), %rax
    vmovupd %ymm2, (%rsi,%rax,8)
    leaq    (%rax,%r13), %rax
    vmovupd %ymm3, (%rsi,%rax,8)

    /* End of 4x4 Kernel */
    addq    $4, %r11              /* i_block += 4 */
    jmp     .L_loop_i

.L_cleanup_i:
    /* Handle remainder rows (1, 2, or 3) for current full 4-column block */
    /* Uses scalar micro-kernel: Mr x 4 */
    /* Args: RSI=C_ptr, RDI=A_ptr, RDX=B_ptr, RCX=nk, R8=Mr, R9=4, R10=j_block, R11=i_block */
    /* We jump to scalar kernel with Mr = ni - i_block, Nr = 4 */
    movq    %r15, %rax
    subq    %r11, %rax            /* Mr = ni - i_block */
    movq    %rax, %r8             /* Mr */
    movq    $4, %r9               /* Nr = 4 */
    jmp     .L_scalar_kernel_entry

.L_next_j:
    addq    $4, %r10              /* j_block += 4 */
    jmp     .L_loop_j

.L_cleanup_j:
    /* Handle remainder columns (1, 2, or 3) for all row blocks */
    /* First, full 4-row blocks with remainder columns (4 x Nr) */
    xorq    %r11, %r11            /* i_block = 0 */
.L_cleanup_j_loop_i:
    cmpq    %r15, %r11
    jge     .L_cleanup_j_rem_i    /* Done full row blocks, do remainder rows */

    /* Compute pointers for this row block (4 rows) and remainder columns */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%r12,%rax,8), %rsi   /* C_ptr */

    movq    %r11, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rdi   /* A_ptr */

    leaq    (%rbp,%r10,8), %rdx   /* B_ptr */

    /* Scalar kernel 4 x Nr */
    movq    $4, %r8               /* Mr = 4 */
    movq    %r13, %rax
    subq    %r10, %rax            /* Nr = nj - j_block */
    movq    %rax, %r9
    jmp     .L_scalar_kernel_entry

.L_cleanup_j_rem_i:
    /* Remainder rows (Mr) x Remainder columns (Nr) */
    cmpq    %r15, %r11            /* i_block already at ni? */
    jge     .L_epilogue           /* All done */

    /* Loop over remainder row blocks (size 1,2,3) */
.L_cleanup_j_rem_i_loop:
    cmpq    %r15, %r11
    jge     .L_epilogue

    /* Compute pointers */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%r12,%rax,8), %rsi   /* C_ptr */

    movq    %r11, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rdi   /* A_ptr */

    leaq    (%rbp,%r10,8), %rdx   /* B_ptr */

    /* Mr = min(4, ni - i_block), Nr = nj - j_block */
    movq    %r15, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    cmovg   %rax, %r8             /* Mr = min(4, rem) but loop steps by 1? No, we process one block. */
    /* Actually process one row block of size Mr <=3 */
    movq    %rax, %r8
    cmpq    $4, %r8
    jle     1f
    movq    $4, %r8               /* Should not happen as main loop handled 4 */
1:
    movq    %r13, %rax
    subq    %r10, %rax
    movq    %rax, %r9             /* Nr */
    jmp     .L_scalar_kernel_entry

/* ========== SCALAR MICRO-KERNEL (Mr x Nr) ========== */
/* Inputs:
 * RSI = C_ptr (Mr rows, Nr cols, row stride nj*8)
 * RDI = A_ptr (Mr rows, nk cols, row stride nk*8)
 * RDX = B_ptr (nk rows, Nr cols, row stride nj*8)
 * RCX = nk (R14)
 * R8  = Mr (rows)
 * R9  = Nr (cols)
 * R13 = nj (ldc, ldb)
 * R14 = nk (lda)
 * Stack: Alpha_vec (-80), Beta_vec (-112)
 * Clobbers: RAX, RBX, RCX, RDX, RSI, RDI, R10, R11, XMM0-XMM5
 * Returns: via jump to .L_scalar_kernel_return (address in R11)
 */
.align 16
.L_scalar_kernel_entry:
    movq    %r14, %rcx            /* nk */
    vmovupd -112(%rbp), %xmm4     /* Beta (low 64 bits) */
    vmovupd -80(%rbp), %xmm5      /* Alpha (low 64 bits) */

    /* Initialize C = Beta * C */
    xorq    %rax, %rax            /* i = 0 */
.L_sk_init_i:
    cmpq    %r8, %rax
    jge     .L_sk_accum
    xorq    %rbx, %rbx            /* j = 0 */
.L_sk_init_j:
    cmpq    %r9, %rbx
    jge     .L_sk_init_i_next
    /* C[i*nj + j] *= Beta */
    vmovsd  (%rsi,%rax,%r13,8,%rbx,8), %xmm0  /* Wait: addressing. C_ptr + i*nj*8 + j*8 */
    /* Correct: RSI is base. Offset = (i * nj + j) * 8 */
    movq    %rax, %r10
    imulq   %r13, %r10            /* i * nj */
    addq    %rbx, %r10            /* + j */
    vmovsd  (%rsi,%r10,8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    incq    %rbx
    jmp     .L_sk_init_j
.L_sk_init_i_next:
    incq    %rax
    jmp     .L_sk_init_i

.L_sk_accum:
    /* Accumulate Alpha * A * B */
    xorq    %rcx, %rcx            /* k = 0 */
.L_sk_k_loop:
    cmpq    %r14, %rcx
    jge     .L_scalar_kernel_return

    xorq    %rax, %rax            /* i = 0 */
.L_sk_i_loop:
    cmpq    %r8, %rax
    jge     .L_sk_k_next

    /* Load A_ik = A[i, k] = A_ptr[i*nk + k] */
    movq    %rax, %r10
    imulq   %r14, %r10            /* i * nk */
    addq    %rcx, %r10            /* + k */
    vmovsd  (%rdi,%r10,8), %xmm0  /* A_ik */
    vmulsd  %xmm5, %xmm0, %xmm0   /* Alpha * A_ik -> xmm0 */

    xorq    %rbx, %rbx            /* j = 0 */
.L_sk_j_loop:
    cmpq    %r9, %rbx
    jge     .L_sk_i_next

    /* Load B_kj = B[k, j] = B_ptr[k*nj + j] */
    movq    %rcx, %r11
    imulq   %r13, %r11            /* k * nj */
    addq    %rbx, %r11            /* + j */
    vmovsd  (%rdx,%r11,8), %xmm1  /* B_kj */

    /* Load C_ij */
    movq    %rax, %r11
    imulq   %r13, %r11            /* i * nj */
    addq    %rbx, %r11            /* + j */
    vmovsd  (%rsi,%r11,8), %xmm2  /* C_ij */

    /* FMA: C_ij += (Alpha * A_ik) * B_kj */
    vmulsd  %xmm1, %xmm0, %xmm1   /* Alpha * A_ik * B_kj */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r11,8)

    incq    %rbx
    jmp     .L_sk_j_loop

.L_sk_i_next:
    incq    %rax
    jmp     .L_sk_i_loop

.L_sk_k_next:
    incq    %rcx
    jmp     .L_sk_k_loop

.L_scalar_kernel_return:
    /* Return to caller (next block) */
    /* We need to know where to return. 
     * Since we use JMP to enter, we must set a return address in a register before jump.
     * Let's use R11 as link register.
     */
    jmp     *%r11

/* ========== ADJUST CLEANUP CALLS TO SET RETURN ADDRESS ========== */
/* In cleanup sections, replace `jmp .L_scalar_kernel_entry` with:
 * leaq .L_return_label(%rip), %r11
 * jmp .L_scalar_kernel_entry
 * .L_return_label:
 */

.L_cleanup_i:
    /* ... setup Mr, Nr=4 ... */
    leaq    .L_ret_cleanup_i(%rip), %r11
    jmp     .L_scalar_kernel_entry
.L_ret_cleanup_i:
    addq    $4, %r11              /* i_block += 4 */
    jmp     .L_loop_i

.L_cleanup_j_loop_i:
    /* ... setup Mr=4, Nr ... */
    leaq    .L_ret_cleanup_j_i(%rip), %r11
    jmp     .L_scalar_kernel_entry
.L_ret_cleanup_j_i:
    addq    $4, %r11              /* i_block += 4 */
    jmp     .L_cleanup_j_loop_i

.L_cleanup_j_rem_i_loop:
    /* ... setup Mr, Nr ... */
    leaq    .L_ret_cleanup_j_rem_i(%rip), %r11
    jmp     .L_scalar_kernel_entry
.L_ret_cleanup_j_rem_i:
    /* Advance i_block by Mr (which was in R8) */
    addq    %r8, %r11
    jmp     .L_cleanup_j_rem_i_loop

.L_epilogue:
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
