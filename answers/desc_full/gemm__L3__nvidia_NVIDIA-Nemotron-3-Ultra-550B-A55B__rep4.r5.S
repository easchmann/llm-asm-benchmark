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
    /* Allocate 16-byte aligned spill space (6*8=48, +16=64, 16-byte aligned) */
    subq    $16, %rsp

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
    movq    %r14, %rax            /* rax = nk */
    salq    $3, %rax              /* rax = lda = nk * 8 (A row stride) */
    movq    %r13, %rcx            /* rcx = nj */
    salq    $3, %rcx              /* rcx = ldb = ldc = nj * 8 (B/C row stride) */

    /* Outer loop over i (rows of A/C), step 4 */
    xorq    %rdi, %rdi            /* rdi = i = 0 */
.loop_i:
    cmpq    %r12, %rdi
    jge     .all_done             /* if i >= ni, done */

    /* Check if 4 rows remain (i + 3 < ni) */
    leaq    3(%rdi), %rdx
    cmpq    %r12, %rdx
    jl      .loop_i_4rows         /* Jump if 4 full rows available */

    /* --- Tail rows (1, 2, or 3): scalar cleanup per row --- */
    jmp     .scalar_rows

.loop_i_4rows:
    /* Middle loop over j (cols of B/C), step 4 */
    xorq    %rsi, %rsi            /* rsi = j = 0 */
.loop_j:
    cmpq    %r13, %rsi
    jge     .end_j                /* if j >= nj, done with this row strip */

    /* Check if 4 cols remain (j + 3 < nj) */
    leaq    3(%rsi), %rdx
    cmpq    %r13, %rdx
    jl      .loop_j_4cols         /* Jump if 4 full cols available */

    /* --- Tail columns for 4-row strip: scalar cleanup per column --- */
    jmp     .scalar_cols_4rows

/* ================================================================
 * 4x4 Micro-kernel: computes C[i:i+4, j:j+4] += alpha * A[i:i+4, :] * B[:, j:j+4]
 * Registers on entry:
 *   rdi = i, rsi = j
 *   rax = lda, rcx = ldb (=ldc)
 *   rbx = A_base, rbp = B_base, r15 = C_base
 *   ymm8 = alpha, ymm9 = beta
 *   r12=ni, r13=nj, r14=nk
 *   rsp+0 = spill slot for j
 * ================================================================ */
.loop_j_4cols:
    /* Save j (rsi) to spill slot */
    movq    %rsi, (%rsp)          /* save j */

    /* Setup A pointers for 4 rows (k=0) */
    movq    %rdi, %rdx            /* rdx = i */
    imulq   %rax, %rdx            /* rdx = i * lda */
    addq    %rbx, %rdx            /* rdx = A + i*lda (row i) */
    leaq    (%rdx, %rax, 1), %r8  /* r8  = A + (i+1)*lda */
    leaq    (%r8,  %rax, 1), %r9  /* r9  = A + (i+2)*lda */
    leaq    (%r9,  %rax, 1), %r10 /* r10 = A + (i+3)*lda */

    /* Setup B pointer for column j (k=0) */
    movq    (%rsp), %r11          /* r11 = j */
    leaq    (%rbp, %r11, 8), %r11 /* r11 = B + j*8 */

    /* Inner loop counter */
    movq    %r14, %rsi            /* rsi = nk */

    /* Zero accumulators (4 rows x 4 cols) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.loop_k:
    /* Load B[k, j:j+3] (4 doubles) -> ymm4 */
    vmovupd (%r11), %ymm4

    /* Load A[i+0, k], broadcast -> ymm5 */
    vmovsd  (%rdx), %xmm5
    vbroadcastsd %xmm5, %ymm5
    /* Load A[i+1, k], broadcast -> ymm6 */
    vmovsd  (%r8), %xmm6
    vbroadcastsd %xmm6, %ymm6
    /* Load A[i+2, k], broadcast -> ymm7 */
    vmovsd  (%r9), %xmm7
    vbroadcastsd %xmm7, %ymm7
    /* Load A[i+3, k], broadcast -> ymm11 */
    vmovsd  (%r10), %xmm11
    vbroadcastsd %xmm11, %ymm11

    /* FMA: accum += A_ik * B_kj */
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm11, %ymm3

    /* Increment pointers for next k */
    addq    $8, %rdx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    %rcx, %r11            /* B_ptr += ldb */

    /* Decrement counter and loop */
    decq    %rsi
    jnz     .loop_k

    /* ---- Update C tile: C = beta*C + alpha*accum ---- */
    /* Compute C tile base pointer: C + i*ldc + j*8 */
    movq    %rdi, %rsi            /* rsi = i */
    imulq   %rcx, %rsi            /* rsi = i * ldc */
    addq    %r15, %rsi            /* rsi = C + i*ldc */
    movq    (%rsp), %r11          /* r11 = j */
    leaq    (%rsi, %r11, 8), %rsi /* rsi = C + i*ldc + j*8 */

    /* Load C rows (4 rows, 4 cols each) */
    vmovupd (%rsi), %ymm5
    vmovupd (%rsi, %rcx, 1), %ymm6
    vmovupd (%rsi, %rcx, 2), %ymm7
    leaq    (%rsi, %rcx, 2), %rdx
    addq    %rcx, %rdx            /* rdx = C row i+3 */
    vmovupd (%rdx), %ymm11

    /* beta * C */
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm9, %ymm6, %ymm6
    vmulpd  %ymm9, %ymm7, %ymm7
    vmulpd  %ymm9, %ymm11, %ymm11

    /* alpha * accum */
    vmulpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm3, %ymm3

    /* C = beta*C + alpha*accum */
    vaddpd  %ymm0, %ymm5, %ymm0
    vaddpd  %ymm1, %ymm6, %ymm1
    vaddpd  %ymm2, %ymm7, %ymm2
    vaddpd  %ymm3, %ymm11, %ymm3

    /* Store back */
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, (%rsi, %rcx, 1)
    vmovupd %ymm2, (%rsi, %rcx, 2)
    vmovupd %ymm3, (%rdx)

    /* Next j tile */
    movq    (%rsp), %rsi          /* restore j */
    addq    $4, %rsi              /* j += 4 */
    jmp     .loop_j

.end_j:
    addq    $4, %rdi              /* i += 4 */
    jmp     .loop_i

/* ================================================================
 * Scalar cleanup for tail columns within a 4-row strip
 * rdi = i (base row, 0 <= i <= ni-4)
 * rsi = j (current column, 4*floor(nj/4) <= j < nj)
 * r13 = nj, r14 = nk
 * rax = lda, rcx = ldc
 * rbx = A, rbp = B, r15 = C
 * xmm8 = alpha (low), xmm9 = beta (low)
 * rsp+0 = spill slot (free)
 * ================================================================ */
.scalar_cols_4rows:
    movq    %rsi, %r10            /* r10 = j (saved across row loop) */
.scalar_col_loop:
    cmpq    %r13, %r10
    jge     .end_j                /* done with this row strip */

    /* Process 4 rows for this column j */
    xorq    %r9, %r9              /* row = 0 */
.scalar_row_loop_4:
    cmpq    $4, %r9
    jge     .scalar_col_next

    /* A row base for this row: A[(i+r9), 0] */
    movq    %rdi, %r11
    addq    %r9, %r11             /* r11 = i + r9 */
    imulq   %rax, %r11            /* r11 = (i+r9)*lda */
    addq    %rbx, %r11            /* r11 = A[(i+r9), 0] */

    /* C element pointer: C[(i+r9), j] */
    movq    %rdi, %rdx
    addq    %r9, %rdx             /* rdx = i + r9 */
    imulq   %rcx, %rdx            /* rdx = (i+r9)*ldc */
    addq    %r15, %rdx            /* rdx = C[(i+r9), 0] */
    leaq    (%rdx, %r10, 8), %rdx /* rdx = C[(i+r9), j] */

    /* B column base: B + j*8 */
    leaq    (%rbp, %r10, 8), %r8  /* r8 = B + j*8 */

    /* Dot product over k */
    vxorpd  %xmm0, %xmm0, %xmm0   /* acc = 0 */
    xorq    %rsi, %rsi            /* k = 0 */
    movq    %r11, %r11            /* A_ptr = A_row_base */
    movq    %r8, %r11             /* B_ptr = B_col_base */
.scalar_k_loop_col:
    cmpq    %r14, %rsi
    jge     .scalar_k_done_col

    vmovsd  (%r11), %xmm1         /* A[i+r9, k] */
    vmovsd  (%r8), %xmm2          /* B[k, j] */
    vmulsd  %xmm2, %xmm1, %xmm1   /* A*B */
    vaddsd  %xmm1, %xmm0, %xmm0   /* acc += */

    addq    $8, %r11              /* A_ptr += 8 */
    addq    %rcx, %r8             /* B_ptr += ldb */
    incq    %rsi
    jmp     .scalar_k_loop_col

.scalar_k_done_col:
    /* Load C, scale, add, store */
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1   /* beta * C */
    vfmadd231sd %xmm8, %xmm0, %xmm1 /* + alpha * acc */
    vmovsd  %xmm1, (%rdx)

    incq    %r9
    jmp     .scalar_row_loop_4

.scalar_col_next:
    incq    %r10                  /* j++ */
    jmp     .scalar_col_loop

/* ================================================================
 * Scalar cleanup for tail rows (1, 2, or 3 rows)
 * rdi = i (current row, 4*floor(ni/4) <= i < ni)
 * ================================================================ */
.scalar_rows:
    /* Precompute A row base for this i */
    movq    %rdi, %r10
    imulq   %rax, %r10
    addq    %rbx, %r10            /* r10 = A[i, 0] (keep for row) */

    /* C row base for this i */
    movq    %rdi, %rdx
    imulq   %rcx, %rdx
    addq    %r15, %rdx            /* rdx = C[i, 0] */

    xorq    %rsi, %rsi            /* j = 0 */
.scalar_row_col_loop:
    cmpq    %r13, %rsi
    jge     .scalar_row_next

    /* B column base: B + j*8 */
    leaq    (%rbp, %rsi, 8), %r8  /* r8 = B + j*8 */

    /* Dot product over k */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9              /* k = 0 */
    movq    %r10, %r11            /* A_ptr = A[i, 0] */
    movq    %r8, %r10             /* B_ptr = B + j*8 */
.scalar_row_k_loop:
    cmpq    %r14, %r9
    jge     .scalar_row_k_done

    vmovsd  (%r11), %xmm1         /* A[i, k] */
    vmovsd  (%r10), %xmm2         /* B[k, j] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r11
    addq    %rcx, %r10
    incq    %r9
    jmp     .scalar_row_k_loop

.scalar_row_k_done:
    /* C[i, j] = beta*C[i, j] + alpha*acc */
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vfmadd231sd %xmm8, %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rdx              /* next column in C row */
    incq    %rsi                  /* j++ */
    jmp     .scalar_row_col_loop

.scalar_row_next:
    incq    %rdi
    jmp     .scalar_rows

.all_done:
    vzeroupper
    /* Epilogue */
    addq    $16, %rsp             /* deallocate spill space */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
