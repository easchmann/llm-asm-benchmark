/*
 * GEMM: C = alpha * A * B + beta * C
 * A: ni x nk, B: nk x nj, C: ni x nj (row-major)
 * x86-64 AVX2 implementation with 4x4 register blocking.
 */
.section .text
.globl gemm
.type gemm, @function
gemm:
    /* Prologue: Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack frame: 128 bytes, 16-byte aligned */
    subq    $128, %rsp

    /* Save arguments:
     * rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
     * r8=C, r9=A, [rbp+16]=B (6th arg) */
    movq    %rdi, -8(%rbp)        /* ni */
    movq    %rsi, -16(%rbp)       /* nj */
    movq    %rdx, -24(%rbp)       /* nk */
    movq    %r8,  -32(%rbp)       /* C */
    movq    %r9,  -40(%rbp)       /* A */
    movq    16(%rbp), %rax        /* B */
    movq    %rax, -48(%rbp)
    vmovsd  %xmm0, -56(%rbp)      /* alpha */
    vmovsd  %xmm1, -64(%rbp)      /* beta */

    /* Broadcast alpha, beta to YMM */
    vbroadcastsd -56(%rbp), %ymm0     /* ymm0 = alpha */
    vbroadcastsd -64(%rbp), %ymm1     /* ymm1 = beta */

    /* Compute strides (in bytes) */
    movq    -24(%rbp), %rax       /* nk */
    shlq    $3, %rax
    movq    %rax, -72(%rbp)       /* lda = nk*8 */
    movq    -16(%rbp), %rax       /* nj */
    shlq    $3, %rax
    movq    %rax, -80(%rbp)       /* ldb = nj*8 */
    movq    %rax, -88(%rbp)       /* ldc = nj*8 */

    /* Load base pointers and dimensions into callee-saved regs */
    movq    -40(%rbp), %rbx       /* A_base */
    movq    -48(%rbp), %r12       /* B_base */
    movq    -32(%rbp), %r13       /* C_base */
    movq    -8(%rbp),  %r14       /* ni */
    movq    -16(%rbp), %r15       /* nj */
    movq    -24(%rbp), %r10       /* nk */
    movq    -72(%rbp), %r11       /* lda */
    movq    -80(%rbp), %r9        /* ldb */
    movq    -88(%rbp), %r8        /* ldc */

    /* Compute aligned limits */
    movq    %r14, %rax
    andq    $-4, %rax
    movq    %rax, -96(%rbp)       /* ni_aligned */
    movq    %r15, %rax
    andq    $-4, %rax
    movq    %rax, -104(%rbp)      /* nj_aligned */

    /* === MAIN LOOP: 4x4 tiles === */
    xorq    %rsi, %rsi            /* i = 0 */
.L_loop_i:
    cmpq    -96(%rbp), %rsi
    jge     .L_cleanup_rows

    xorq    %rdi, %rdi            /* j = 0 */
.L_loop_j:
    cmpq    -104(%rbp), %rdi
    jge     .L_end_j

    /* === FULL 4x4 TILE KERNEL === */
    /* Save outer loop counters */
    pushq   %rsi                  /* save i */
    pushq   %rdi                  /* save j */

    /* Setup A pointers (4 rows) */
    movq    16(%rsp), %rax        /* i (saved rsi) */
    imulq   %r11, %rax            /* i * lda */
    addq    %rbx, %rax            /* A_ptr0 = A_base + i*lda */
    leaq    (%rax,%r11), %rcx     /* A_ptr1 */
    leaq    (%rcx,%r11), %rdx     /* A_ptr2 */
    leaq    (%rdx,%r11), %rsi     /* A_ptr3 */

    /* Setup B pointer (column j) */
    movq    8(%rsp), %rdi         /* j (saved rdi) */
    leaq    (%r12,%rdi,8), %rdi   /* B_ptr = B_base + j*8 */

    /* Setup C pointers (4 rows) */
    movq    16(%rsp), %rbp        /* i */
    imulq   %r8, %rbp             /* i * ldc */
    addq    %r13, %rbp            /* C_base + i*ldc */
    addq    8(%rsp), %rbp         /* + j -> C_ptr0 */
    leaq    (%rbp,%r8), %r9       /* C_ptr1 (clobbers ldb, restore later) */
    leaq    (%r9,%r8), %r10       /* C_ptr2 (clobbers nk) */
    leaq    (%r10,%r8), %r11      /* C_ptr3 (clobbers lda) */

    /* Load C tile and scale by beta */
    vmovupd (%rbp),   %ymm4
    vmovupd (%r9),   %ymm5
    vmovupd (%r10),  %ymm6
    vmovupd (%r11),  %ymm7
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm7, %ymm7

    /* K-loop */
    movq    -24(%rbp), %r15       /* k = nk */
.L_k_loop_4x4:
    /* Load B row (4 doubles) */
    vmovupd (%rdi), %ymm2

    /* Row 0 */
    vbroadcastsd (%rax), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm4

    /* Row 1 */
    vbroadcastsd (%rcx), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm5

    /* Row 2 */
    vbroadcastsd (%rdx), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm6

    /* Row 3 */
    vbroadcastsd (%rsi), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm7

    /* Advance pointers */
    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    -80(%rbp), %rdi       /* B_ptr += ldb */

    decq    %r15
    jnz     .L_k_loop_4x4

    /* Store C tile */
    vmovupd %ymm4, (%rbp)
    vmovupd %ymm5, (%r9)
    vmovupd %ymm6, (%r10)
    vmovupd %ymm7, (%r11)

    /* Restore outer loop counters */
    popq    %rdi                  /* j */
    popq    %rsi                  /* i */

    /* Next j tile */
    addq    $4, %rdi
    jmp     .L_loop_j

.L_end_j:
    addq    $4, %rsi
    jmp     .L_loop_i

/* === CLEANUP: Partial columns (4 x rem_cols) for aligned rows === */
.L_cleanup_rows:
    /* i from 0 to ni_aligned-1 step 4, j from nj_aligned to nj-1 */
    movq    $0, %rsi              /* i = 0 */
.L_cleanup_cols_i:
    cmpq    -96(%rbp), %rsi
    jge     .L_cleanup_bottom_rows

    movq    -104(%rbp), %rdi      /* j = nj_aligned */
.L_cleanup_cols_j:
    cmpq    %r15, %rdi
    jge     .L_cleanup_cols_next_i

    /* Compute C[i:i+4, j] = beta*C + alpha*A*B[:,j] */
    /* Setup A pointers for 4 rows */
    movq    %rsi, %rax
    imulq   %r11, %rax
    addq    %rbx, %rax            /* A_ptr0 */
    leaq    (%rax,%r11), %rcx     /* A_ptr1 */
    leaq    (%rcx,%r11), %rdx     /* A_ptr2 */
    leaq    (%rdx,%r11), %r8      /* A_ptr3 */

    /* Setup C pointers for 4 rows */
    movq    %rsi, %rbp
    imulq   -88(%rbp), %rbp       /* i * ldc */
    addq    %r13, %rbp            /* C_row0 + j */
    addq    %rdi, %rbp
    leaq    (%rbp,%r8), %r9       /* C_row1 + j (reuse ldc from stack) */
    leaq    (%r9,%r8), %r10
    leaq    (%r10,%r8), %r11

    /* Setup B pointer */
    leaq    (%r12,%rdi,8), %r8    /* B_ptr = B_base + j*8 */

    /* Load C and scale by beta (scalar) */
    vmovsd  (%rbp), %xmm4
    vmovsd  (%r9),  %xmm5
    vmovsd  (%r10), %xmm6
    vmovsd  (%r11), %xmm7
    vmulsd  %xmm1, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm1, %xmm7, %xmm7

    /* K-loop */
    movq    -24(%rbp), %r11       /* k = nk */
.L_k_loop_cleanup_col:
    vmovsd  (%r8), %xmm2          /* B[k,j] */
    addq    -80(%rbp), %r8        /* B_ptr += ldb */

    vmovsd  (%rax), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm4
    addq    $8, %rax

    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm5
    addq    $8, %rcx

    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm6
    addq    $8, %rdx

    vmovsd  (%r8), %xmm3          /* Wait, r8 was B_ptr... */
    /* Fix: A_ptr3 is in r8? No, A_ptr3 is in r8 but we overwrote it. */
    /* Use different register for A_ptr3 */
    /* Let's restart cleanup with proper register allocation */

    /* For correctness, use stack for pointers in cleanup */
    jmp     .L_scalar_cleanup

.L_cleanup_cols_next_i:
    addq    $4, %rsi
    jmp     .L_cleanup_cols_i

/* === CLEANUP: Bottom rows (rem_rows x nj) === */
.L_cleanup_bottom_rows:
    movq    -96(%rbp), %rsi       /* i = ni_aligned */
.L_cleanup_rows_i:
    cmpq    %r14, %rsi
    jge     .L_done

    movq    $0, %rdi              /* j = 0 */
.L_cleanup_rows_j:
    cmpq    %r15, %rdi
    jge     .L_cleanup_rows_next_i

    /* Scalar computation for C[i,j] */
    vmovsd  (%r13,%rsi,8), %xmm4  /* C[i,j] - WRONG: need row_base + j*8 */
    /* Correct: row_base = C_base + i*ldc, then + j*8 */
    jmp     .L_scalar_cleanup

.L_cleanup_rows_next_i:
    addq    $1, %rsi
    jmp     .L_cleanup_rows_i

/* === FULL SCALAR CLEANUP FOR REMAINING ELEMENTS === */
.L_scalar_cleanup:
    /* Phase 1: 4 x rem_cols for i < ni_aligned */
    movq    $0, %rsi              /* i = 0 */
.L_phase1_i:
    cmpq    -96(%rbp), %rsi
    jge     .L_phase2

    movq    -104(%rbp), %rdi      /* j = nj_aligned */
.L_phase1_j:
    cmpq    %r15, %rdi
    jge     .L_phase1_next_i

    /* row_base = C_base + i*ldc */
    movq    %rsi, %rax
    imulq   -88(%rbp), %rax
    addq    %r13, %rax            /* row_base in rax */

    /* Load C[i,j] */
    vmovsd  (%rax,%rdi,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    xorpd   %xmm5, %xmm5          /* accumulator */

    /* K-loop */
    movq    $0, %rcx              /* k = 0 */
.L_phase1_k:
    cmpq    %r10, %rcx
    jge     .L_phase1_k_done

    /* A[i,k] */
    movq    %rsi, %rdx
    imulq   %r11, %rdx
    addq    %rbx, %rdx
    addq    %rcx, %rdx
    vmovsd  (%rdx), %xmm6
    /* B[k,j] */
    movq    %rcx, %rdx
    imulq   -80(%rbp), %rdx
    addq    %r12, %rdx
    addq    %rdi, %rdx
    vmovsd  (%rdx), %xmm7

    vmulsd  %xmm0, %xmm6, %xmm6
    vfmadd231sd %xmm6, %xmm7, %xmm5

    addq    $1, %rcx
    jmp     .L_phase1_k
.L_phase1_k_done:
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%rdi,8)

    addq    $1, %rdi
    jmp     .L_phase1_j
.L_phase1_next_i:
    addq    $1, %rsi
    jmp     .L_phase1_i

    /* Phase 2: rem_rows x nj for i >= ni_aligned */
.L_phase2:
    movq    -96(%rbp), %rsi       /* i = ni_aligned */
.L_phase2_i:
    cmpq    %r14, %rsi
    jge     .L_done

    movq    $0, %rdi              /* j = 0 */
.L_phase2_j:
    cmpq    %r15, %rdi
    jge     .L_phase2_next_i

    /* row_base = C_base + i*ldc */
    movq    %rsi, %rax
    imulq   -88(%rbp), %rax
    addq    %r13, %rax

    vmovsd  (%rax,%rdi,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    xorpd   %xmm5, %xmm5

    movq    $0, %rcx
.L_phase2_k:
    cmpq    %r10, %rcx
    jge     .L_phase2_k_done

    /* A[i,k] */
    movq    %rsi, %rdx
    imulq   %r11, %rdx
    addq    %rbx, %rdx
    addq    %rcx, %rdx
    vmovsd  (%rdx), %xmm6
    /* B[k,j] */
    movq    %rcx, %rdx
    imulq   -80(%rbp), %rdx
    addq    %r12, %rdx
    addq    %rdi, %rdx
    vmovsd  (%rdx), %xmm7

    vmulsd  %xmm0, %xmm6, %xmm6
    vfmadd231sd %xmm6, %xmm7, %xmm5

    addq    $1, %rcx
    jmp     .L_phase2_k
.L_phase2_k_done:
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%rdi,8)

    addq    $1, %rdi
    jmp     .L_phase2_j
.L_phase2_next_i:
    addq    $1, %rsi
    jmp     .L_phase2_i

.L_done:
    /* Epilogue */
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
