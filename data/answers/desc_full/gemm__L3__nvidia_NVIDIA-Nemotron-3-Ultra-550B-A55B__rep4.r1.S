/* gemm.S - AVX2 implementation of C = alpha*A*B + beta*C */
/* System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 */

.section .text
.balign 32
.globl gemm
.type gemm, @function

gemm:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp             /* Stack slot for inner loop counter (nk) */

    /* Argument assignment to callee-saved registers */
    movq    %rdi, %r12            /* r12 = ni */
    movq    %rsi, %r13            /* r13 = nj */
    movq    %rdx, %r14            /* r14 = nk */
    movq    %rcx, %r15            /* r15 = C (base) */
    movq    %r8,  %rbx            /* rbx = A (base) */
    movq    %r9,  %rbp            /* rbp = B (base) */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm8    /* ymm8  = alpha (4 copies) */
    vbroadcastsd  %xmm1, %ymm9    /* ymm9  = beta  (4 copies) */

    /* Precompute row strides in bytes */
    movq    %r14, %r8             /* r8 = nk */
    salq    $3, %r8               /* r8 = lda = nk * 8 (A row stride) */
    movq    %r13, %r9             /* r9 = nj */
    salq    $3, %r9               /* r9 = ldb = nj * 8 (B row stride) */
    movq    %r9, %r10             /* r10 = ldc = nj * 8 (C row stride) */

    /* Outer loop over i (rows of A/C), step 4 */
    xorq    %rax, %rax            /* rax = i = 0 */
.loop_i:
    cmpq    %r12, %rax
    jge     .end_i                /* if i >= ni, done */

    /* Check if 4 rows remain (i + 3 < ni) */
    leaq    3(%rax), %rdx
    cmpq    %r12, %rdx
    jl      .loop_i_4rows         /* Jump if 4 full rows available */

    /* --- Tail rows (1, 2, or 3) --- */
    jmp     .loop_i_tail

.loop_i_4rows:
    /* Middle loop over j (cols of B/C), step 4 */
    xorq    %rcx, %rcx            /* rcx = j = 0 */
.loop_j:
    cmpq    %r13, %rcx
    jge     .end_j                /* if j >= nj, done with this row strip */

    /* Check if 4 cols remain (j + 3 < nj) */
    leaq    3(%rcx), %rdx
    cmpq    %r13, %rdx
    jl      .loop_j_4cols         /* Jump if 4 full cols available */

    /* --- Tail cols (1, 2, or 3) for 4-row strip --- */
    jmp     .loop_j_tail

/* ================================================================
 * 4x4 Micro-kernel: computes C[i:i+4, j:j+4] += alpha * A[i:i+4, :] * B[:, j:j+4]
 * Registers on entry:
 *   rax = i, rcx = j
 *   r8 = lda, r9 = ldb, r10 = ldc
 *   rbx = A_base, rbp = B_base, r15 = C_base
 *   ymm8 = alpha, ymm9 = beta
 *   r12=ni, r13=nj, r14=nk
 * ================================================================ */
.loop_j_4cols:
    /* Save j (rcx) and ldc (r10) as they will be clobbered */
    movq    %rcx, %r11            /* r11 = j (saved) */
    movq    %r10, %rcx            /* rcx = ldc (saved) */
    movq    %r8, %r10             /* r10 = lda (saved) */
    movq    %rcx, %r8             /* r8 = ldc (for C store) */

    /* Setup A pointers for 4 rows (k=0) */
    movq    %rax, %rsi            /* rsi = i */
    imulq   %r10, %rsi            /* rsi = i * lda */
    addq    %rbx, %rsi            /* rsi = A + i*lda (row i) */
    leaq    (%rsi, %r10, 1), %rdi /* rdi = A + (i+1)*lda (row i+1) */
    leaq    (%rdi, %r10, 1), %rdx /* rdx = A + (i+2)*lda (row i+2) */
    leaq    (%rdx, %r10, 1), %rcx /* rcx = A + (i+3)*lda (row i+3) */

    /* Setup B pointer for column j (k=0) */
    leaq    (%rbp, %r11, 8), %r11 /* r11 = B + j*8 (col j) */

    /* Initialize inner loop counter (nk) on stack */
    movq    %r14, -8(%rsp)        /* [rsp-8] = nk */

    /* Zero accumulators (4 rows x 4 cols) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.loop_k:
    /* Load B[k, j:j+3] (4 doubles) -> ymm4 */
    vmovupd (%r11), %ymm4

    /* Load A[i+0, k], broadcast -> ymm5 */
    vmovsd  (%rsi), %xmm5
    vbroadcastsd %xmm5, %ymm5
    /* Load A[i+1, k], broadcast -> ymm6 */
    vmovsd  (%rdi), %xmm6
    vbroadcastsd %xmm6, %ymm6
    /* Load A[i+2, k], broadcast -> ymm7 */
    vmovsd  (%rdx), %xmm7
    vbroadcastsd %xmm7, %ymm7
    /* Load A[i+3, k], broadcast -> ymm10 (ymm8/9 are alpha/beta) */
    vmovsd  (%rcx), %xmm10
    vbroadcastsd %xmm10, %ymm10

    /* FMA: accum += A_ik * B_kj */
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm10, %ymm3

    /* Increment pointers for next k */
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    addq    $8, %rcx
    addq    %r9, %r11             /* B_ptr += ldb */

    /* Decrement counter and loop */
    decq    -8(%rsp)
    jnz     .loop_k

    /* ---- Update C tile: C = beta*C + alpha*accum ---- */
    /* Compute C tile base pointer: C + i*ldc + j*8 */
    movq    %rax, %rdi            /* rdi = i */
    imulq   %r8, %rdi             /* rdi = i * ldc (r8 holds ldc) */
    addq    %r15, %rdi            /* rdi = C + i*ldc */
    leaq    (%rdi, %r11, 8), %rdi /* rdi = C + i*ldc + j*8 (r11 holds j) */

    /* Load C rows (4 rows, 4 cols each) */
    vmovupd (%rdi), %ymm5
    vmovupd (%rdi, %r8, 1), %ymm6
    vmovupd (%rdi, %r8, 2), %ymm7
    leaq    (%rdi, %r8, 2), %rsi
    addq    %r8, %rsi
    vmovupd (%rsi), %ymm10        /* ymm10 = C row 3 */

    /* beta * C */
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm9, %ymm6, %ymm6
    vmulpd  %ymm9, %ymm7, %ymm7
    vmulpd  %ymm9, %ymm10, %ymm10

    /* alpha * accum */
    vmulpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm3, %ymm3

    /* C = beta*C + alpha*accum */
    vaddpd  %ymm0, %ymm5, %ymm0
    vaddpd  %ymm1, %ymm6, %ymm1
    vaddpd  %ymm2, %ymm7, %ymm2
    vaddpd  %ymm3, %ymm10, %ymm3

    /* Store back */
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, (%rdi, %r8, 1)
    vmovupd %ymm2, (%rdi, %r8, 2)
    vmovupd %ymm3, (%rsi)

    /* Next j tile */
    addq    $4, %r11              /* j += 4 (r11 held j) */
    movq    %r11, %rcx            /* Restore j to rcx for loop condition */
    jmp     .loop_j

/* ================================================================
 * Tail columns (1-3) for a 4-row strip
 * Registers: rax=i, rcx=j (start), r13=nj, r14=nk
 * r8=lda, r9=ldb, r10=ldc, rbx=A, rbp=B, r15=C
 * ymm8=alpha, ymm9=beta
 * ================================================================ */
.loop_j_tail:
    /* Save j (rcx) -> r11 */
    movq    %rcx, %r11            /* r11 = j_start */

    /* Setup A row pointers for 4 rows (same as microkernel) */
    movq    %rax, %rsi
    imulq   %r8, %rsi
    addq    %rbx, %rsi            /* rsi = A_i */
    leaq    (%rsi, %r8, 1), %rdi  /* rdi = A_i+1 */
    leaq    (%rdi, %r8, 1), %rdx  /* rdx = A_i+2 */
    leaq    (%rdx, %r8, 1), %rcx  /* rcx = A_i+3 */

    /* Loop over remaining columns j_rem from r11 to nj-1 */
    movq    %r11, %rcx            /* rcx = j_rem */
.loop_j_rem:
    cmpq    %r13, %rcx
    jge     .end_j                /* Done with columns for this strip */

    /* B column base for this j_rem */
    leaq    (%rbp, %rcx, 8), %r11 /* r11 = B + j_rem*8 */

    /* Process 4 rows (r=0..3) */
    /* Row 0 (rsi) */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10            /* k = 0 */
.dot_k_0:
    cmpq    %r14, %r10
    jge     .dot_k_0_done
    vmovsd  (%rsi, %r10, 8), %xmm1
    vmulsd  (%r11, %r10, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .dot_k_0
.dot_k_0_done:
    /* C = beta*C + alpha*dot */
    vmovsd  (%r15, %rax, 8), %xmm1     /* C[i, j_rem] - wait, C base is r15, row i is rax*ldc */
    /* Correct C address: C + i*ldc + j_rem*8 */
    movq    %rax, %r10
    imulq   %r8, %r10             /* i*lda? No, ldc is in r8? No, r8=lda. ldc was in r8 but overwritten? */
    /* In .loop_j_tail, r8=lda, r9=ldb, r10=ldc? No, r10 used for k. ldc is lost. */
    /* Recompute ldc = nj*8 = r13*8 */
    movq    %r13, %r10
    salq    $3, %r10                /* r10 = ldc */
    movq    %rax, %r12
    imulq   %r10, %r12            /* r12 = i*ldc */
    leaq    (%r15, %r12, 1), %r12 /* r12 = C_row_i */
    vmovsd  (%r12, %rcx, 8), %xmm1 /* Load C[i, j_rem] */
    vmulsd  %xmm9, %xmm1, %xmm1    /* beta * C (xmm9=beta scalar? ymm9 is vector. Use xmm9 low) */
    vmulsd  %xmm8, %xmm0, %xmm0    /* alpha * dot (xmm8=alpha scalar) */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rcx, 8) /* Store */

    /* Row 1 (rdi) */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10
.dot_k_1:
    cmpq    %r14, %r10
    jge     .dot_k_1_done
    vmovsd  (%rdi, %r10, 8), %xmm1
    vmulsd  (%r11, %r10, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .dot_k_1
.dot_k_1_done:
    leaq    (%r12, %r10, 1), %r12 /* r12 = C_row_i+1 (r10=ldc) */
    vmovsd  (%r12, %rcx, 8), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rcx, 8)

    /* Row 2 (rdx) */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10
.dot_k_2:
    cmpq    %r14, %r10
    jge     .dot_k_2_done
    vmovsd  (%rdx, %r10, 8), %xmm1
    vmulsd  (%r11, %r10, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .dot_k_2
.dot_k_2_done:
    leaq    (%r12, %r10, 1), %r12
    vmovsd  (%r12, %rcx, 8), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rcx, 8)

    /* Row 3 (rcx - but rcx is j_rem! A_i+3 is in rcx? No, rcx was j_rem. A_i+3 was in rcx but overwritten by j_rem loop var. */
    /* A_i+3 pointer is lost. Need to save it. */
    /* This is getting messy. Simpler: Use a unified scalar cleanup for all tail cases. */
    /* Jump to generic scalar cleanup for the remainder of the matrix. */
    jmp     .scalar_cleanup_entry

.end_j:
    addq    $4, %rax                /* i += 4 */
    jmp     .loop_i

/* ================================================================
 * Tail rows (1-3) for all columns
 * ================================================================ */
.loop_i_tail:
    /* Generic scalar cleanup for remaining rows (i to ni-1) and all columns (0 to nj-1) */
    /* Fall through to scalar cleanup */

.scalar_cleanup_entry:
    /* Scalar GEMM for submatrix C[i:ni, 0:nj] */
    /* rax = i_start, r12 = ni, r13 = nj, r14 = nk */
    /* rbx = A, rbp = B, r15 = C */
    /* xmm8 = alpha, xmm9 = beta (low 64 bits) */
    movq    %rax, %r11            /* r11 = i */
.scalar_i_loop:
    cmpq    %r12, %r11
    jge     .all_done

    /* A row base for this i */
    movq    %r11, %rsi
    imulq   %r8, %rsi             /* r8 = lda */
    addq    %rbx, %rsi            /* rsi = A + i*lda */

    /* C row base for this i */
    movq    %r13, %r10
    salq    $3, %r10              /* r10 = ldc = nj*8 */
    movq    %r11, %rdi
    imulq   %r10, %rdi
    addq    %r15, %rdi            /* rdi = C + i*ldc */

    xorq    %rcx, %rcx            /* rcx = j = 0 */
.scalar_j_loop:
    cmpq    %r13, %rcx
    jge     .scalar_i_next

    /* B column base for this j */
    leaq    (%rbp, %rcx, 8), %rdx /* rdx = B + j*8 */

    /* Dot product */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r11, %r11            /* r11 = k = 0 */
.scalar_k_loop:
    cmpq    %r14, %r11
    jge     .scalar_k_done
    vmovsd  (%rsi, %r11, 8), %xmm1     /* A[i, k] */
    vmulsd  (%rdx, %r11, 8), %xmm1, %xmm1 /* * B[k, j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .scalar_k_loop
.scalar_k_done:

    /* C[i, j] = beta*C[i, j] + alpha*dot */
    vmovsd  (%rdi, %rcx, 8), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi, %rcx, 8)

    incq    %rcx
    jmp     .scalar_j_loop

.scalar_i_next:
    incq    %r11
    jmp     .scalar_i_loop

.all_done:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
