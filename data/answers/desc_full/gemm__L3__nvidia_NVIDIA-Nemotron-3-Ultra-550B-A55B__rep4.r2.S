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
    subq    $16, %rsp             /* Stack slots: -8(%rsp)=k_counter, -16(%rsp)=j_save */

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
    salq    $3, %r9               /* r9 = ldc = nj * 8 (C row stride, same as B row stride) */

    /* Outer loop over i (rows of A/C), step 4 */
    xorq    %rax, %rax            /* rax = i = 0 */
.loop_i:
    cmpq    %r12, %rax
    jge     .end_i                /* if i >= ni, done */

    /* Check if 4 rows remain (i + 3 < ni) */
    leaq    3(%rax), %rdx
    cmpq    %r12, %rdx
    jl      .loop_i_4rows         /* Jump if 4 full rows available */

    /* --- Tail rows (1, 2, or 3): fall back to scalar cleanup --- */
    jmp     .scalar_cleanup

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

    /* --- Tail columns for 4-row strip: fall back to scalar cleanup --- */
    jmp     .scalar_cleanup

/* ================================================================
 * 4x4 Micro-kernel: computes C[i:i+4, j:j+4] += alpha * A[i:i+4, :] * B[:, j:j+4]
 * Registers on entry:
 *   rax = i, rcx = j
 *   r8 = lda, r9 = ldc
 *   rbx = A_base, rbp = B_base, r15 = C_base
 *   ymm8 = alpha, ymm9 = beta
 *   r12=ni, r13=nj, r14=nk
 * ================================================================ */
.loop_j_4cols:
    /* Save j (rcx) to stack */
    movq    %rcx, -16(%rsp)       /* save j */

    /* Setup A pointers for 4 rows (k=0) */
    movq    %rax, %rsi            /* rsi = i */
    imulq   %r8, %rsi             /* rsi = i * lda */
    addq    %rbx, %rsi            /* rsi = A + i*lda (row i) */
    leaq    (%rsi, %r8, 1), %rdi  /* rdi = A + (i+1)*lda (row i+1) */
    leaq    (%rdi, %r8, 1), %rdx  /* rdx = A + (i+2)*lda (row i+2) */
    leaq    (%rdx, %r8, 1), %r10  /* r10 = A + (i+3)*lda (row i+3) */

    /* Setup B pointer for column j (k=0) */
    movq    -16(%rsp), %r11       /* r11 = j */
    leaq    (%rbp, %r11, 8), %r11 /* r11 = B + j*8 */

    /* Initialize inner loop counter (nk) on stack */
    movq    %r14, -8(%rsp)        /* k_counter = nk */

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
    /* Load A[i+3, k], broadcast -> ymm11 */
    vmovsd  (%r10), %xmm11
    vbroadcastsd %xmm11, %ymm11

    /* FMA: accum += A_ik * B_kj */
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm11, %ymm3

    /* Increment pointers for next k */
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    addq    $8, %r10
    addq    %r9, %r11             /* B_ptr += ldb (== ldc) */

    /* Decrement counter and loop */
    decq    -8(%rsp)
    jnz     .loop_k

    /* ---- Update C tile: C = beta*C + alpha*accum ---- */
    /* Compute C tile base pointer: C + i*ldc + j*8 */
    movq    %rax, %rdi            /* rdi = i */
    imulq   %r9, %rdi             /* rdi = i * ldc */
    addq    %r15, %rdi            /* rdi = C + i*ldc */
    movq    -16(%rsp), %r11       /* r11 = j */
    leaq    (%rdi, %r11, 8), %rdi /* rdi = C + i*ldc + j*8 */

    /* Load C rows (4 rows, 4 cols each) */
    vmovupd (%rdi), %ymm5
    vmovupd (%rdi, %r9, 1), %ymm6
    vmovupd (%rdi, %r9, 2), %ymm7
    leaq    (%rdi, %r9, 3), %rsi  /* rsi = C row i+3 */
    vmovupd (%rsi), %ymm11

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
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, (%rdi, %r9, 1)
    vmovupd %ymm2, (%rdi, %r9, 2)
    vmovupd %ymm3, (%rsi)

    /* Next j tile */
    movq    -16(%rsp), %rcx       /* restore j to rcx */
    addq    $4, %rcx              /* j += 4 */
    jmp     .loop_j

.end_j:
    addq    $4, %rax              /* i += 4 */
    jmp     .loop_i

.end_i:
    /* All rows processed by 4x4 kernels (ni multiple of 4) */
    jmp     .all_done

/* ================================================================
 * Scalar cleanup for remaining rows/columns
 * r11 = i_start (passed in rax), r12=ni, r13=nj, r14=nk
 * r8=lda, r9=ldc, rbx=A, rbp=B, r15=C
 * xmm8=alpha (low), xmm9=beta (low)
 * ================================================================ */
.scalar_cleanup:
    movq    %rax, %r11            /* r11 = i */
.scalar_i_loop:
    cmpq    %r12, %r11
    jge     .all_done

    /* A row base for this i */
    movq    %r11, %rsi
    imulq   %r8, %rsi
    addq    %rbx, %rsi            /* rsi = A + i*lda */

    /* C row base for this i */
    movq    %r11, %rdi
    imulq   %r9, %rdi
    addq    %r15, %rdi            /* rdi = C + i*ldc */

    xorq    %rcx, %rcx            /* rcx = j = 0 */
.scalar_j_loop:
    cmpq    %r13, %rcx
    jge     .scalar_i_next

    /* B column base for this j */
    leaq    (%rbp, %rcx, 8), %rdx /* rdx = B + j*8 */

    /* Dot product over k */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10            /* r10 = k = 0 */
.scalar_k_loop:
    cmpq    %r14, %r10
    jge     .scalar_k_done
    vmovsd  (%rsi, %r10, 8), %xmm1     /* A[i, k] */
    vmulsd  (%rdx, %r10, 8), %xmm1, %xmm1 /* * B[k, j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .scalar_k_loop
.scalar_k_done:

    /* C[i, j] = beta*C[i, j] + alpha*dot */
    vmovsd  (%rdi, %rcx, 8), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1    /* beta * C */
    vmulsd  %xmm8, %xmm0, %xmm0    /* alpha * dot */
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
