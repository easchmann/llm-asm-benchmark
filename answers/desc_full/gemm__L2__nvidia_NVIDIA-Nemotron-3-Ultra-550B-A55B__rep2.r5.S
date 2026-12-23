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

    /* Stack frame: 256 bytes, 16-byte aligned */
    subq    $256, %rsp

    /* Save arguments */
    movq    %rdi, -8(%rbp)        /* ni */
    movq    %rsi, -16(%rbp)       /* nj */
    movq    %rdx, -24(%rbp)       /* nk */
    movq    %rcx, -32(%rbp)       /* C */
    movq    %r8,  -40(%rbp)       /* A */
    movq    %r9,  -48(%rbp)       /* B */
    vmovsd  %xmm0, -56(%rbp)      /* alpha */
    vmovsd  %xmm1, -64(%rbp)      /* beta */

    /* Broadcast alpha, beta to YMM */
    vbroadcastsd -56(%rbp), %ymm0     /* ymm0 = alpha */
    vbroadcastsd -64(%rbp), %ymm1     /* ymm1 = beta */

    /* Compute strides in bytes */
    movq    -24(%rbp), %rax       /* nk */
    shlq    $3, %rax
    movq    %rax, -72(%rbp)       /* lda = nk*8 */
    movq    -16(%rbp), %rax       /* nj */
    shlq    $3, %rax
    movq    %rax, -80(%rbp)       /* ldb = nj*8 */
    movq    %rax, -88(%rbp)       /* ldc = nj*8 */

    /* Base pointers */
    movq    -40(%rbp), %rax       /* A_base */
    movq    %rax, -96(%rbp)
    movq    -48(%rbp), %rax       /* B_base */
    movq    %rax, -104(%rbp)
    movq    -32(%rbp), %rax       /* C_base */
    movq    %rax, -112(%rbp)

    /* Aligned limits */
    movq    -8(%rbp), %rax        /* ni */
    andq    $-4, %rax
    movq    %rax, -120(%rbp)      /* ni_aligned */
    movq    -16(%rbp), %rax       /* nj */
    andq    $-4, %rax
    movq    %rax, -128(%rbp)      /* nj_aligned */

    /* === MAIN LOOP: 4x4 tiles === */
    xorq    %r12, %r12            /* i = 0 */
.L_loop_i:
    cmpq    -120(%rbp), %r12
    jge     .L_cleanup_rows

    xorq    %r13, %r13            /* j = 0 */
.L_loop_j:
    cmpq    -128(%rbp), %r13
    jge     .L_end_j

    /* Setup A pointers for 4 rows */
    movq    %r12, %rax
    imulq   -72(%rbp), %rax       /* i * lda */
    addq    -96(%rbp), %rax       /* A_base + i*lda */
    movq    %rax, %r8             /* A_ptr0 */
    leaq    (%rax, -72(%rbp)), %r9 /* A_ptr1 */
    leaq    (%r9, -72(%rbp)), %r10 /* A_ptr2 */
    leaq    (%r10, -72(%rbp)), %r11 /* A_ptr3 */

    /* Setup B pointer */
    movq    %r13, %rax
    shlq    $3, %rax              /* j*8 */
    addq    -104(%rbp), %rax      /* B_base + j*8 */
    movq    %rax, %r14            /* B_ptr */

    /* Setup C pointers for 4 rows */
    movq    %r12, %rax
    imulq   -88(%rbp), %rax       /* i * ldc */
    addq    -112(%rbp), %rax      /* C_base + i*ldc */
    movq    %r13, %rcx
    shlq    $3, %rcx              /* j*8 */
    addq    %rcx, %rax            /* C_ptr0 */
    movq    %rax, %r15            /* C_ptr0 */
    leaq    (%rax, -88(%rbp)), %rax /* C_ptr1 */
    movq    %rax, -136(%rbp)
    leaq    (%rax, -88(%rbp)), %rax /* C_ptr2 */
    movq    %rax, -144(%rbp)
    leaq    (%rax, -88(%rbp)), %rax /* C_ptr3 */
    movq    %rax, -152(%rbp)

    /* Load C tile and scale by beta */
    vmovupd (%r15), %ymm4
    vmovupd -136(%rbp), %ymm5
    vmovupd -144(%rbp), %ymm6
    vmovupd -152(%rbp), %ymm7
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm7, %ymm7

    /* K-loop */
    movq    -24(%rbp), %rcx       /* k = nk */
.L_k_loop_4x4:
    /* Load B row (4 doubles) */
    vmovupd (%r14), %ymm2

    /* Row 0 */
    vbroadcastsd (%r8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm4

    /* Row 1 */
    vbroadcastsd (%r9), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm5

    /* Row 2 */
    vbroadcastsd (%r10), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm6

    /* Row 3 */
    vbroadcastsd (%r11), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm7

    /* Advance pointers */
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    -80(%rbp), %r14       /* B_ptr += ldb */

    decq    %rcx
    jnz     .L_k_loop_4x4

    /* Store C tile */
    vmovupd %ymm4, (%r15)
    vmovupd %ymm5, -136(%rbp)
    vmovupd %ymm6, -144(%rbp)
    vmovupd %ymm7, -152(%rbp)

    /* Next j tile */
    addq    $4, %r13
    jmp     .L_loop_j

.L_end_j:
    addq    $4, %r12
    jmp     .L_loop_i

/* === CLEANUP: Partial columns (4 x rem_cols) for aligned rows === */
.L_cleanup_rows:
    xorq    %r12, %r12            /* i = 0 */
.L_cleanup_cols_i:
    cmpq    -120(%rbp), %r12
    jge     .L_cleanup_bottom_rows

    movq    -128(%rbp), %r13      /* j = nj_aligned */
.L_cleanup_cols_j:
    cmpq    -16(%rbp), %r13       /* nj */
    jge     .L_cleanup_cols_next_i

    /* Setup A pointers for 4 rows */
    movq    %r12, %rax
    imulq   -72(%rbp), %rax
    addq    -96(%rbp), %rax
    movq    %rax, %r8
    leaq    (%rax, -72(%rbp)), %r9
    leaq    (%r9, -72(%rbp)), %r10
    leaq    (%r10, -72(%rbp)), %r11

    /* Setup C pointers for 4 rows */
    movq    %r12, %rax
    imulq   -88(%rbp), %rax
    addq    -112(%rbp), %rax
    movq    %r13, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    movq    %rax, %r15
    leaq    (%rax, -88(%rbp)), %rax
    movq    %rax, -136(%rbp)
    leaq    (%rax, -88(%rbp)), %rax
    movq    %rax, -144(%rbp)
    leaq    (%rax, -88(%rbp)), %rax
    movq    %rax, -152(%rbp)

    /* Setup B pointer */
    movq    %r13, %rax
    shlq    $3, %rax
    addq    -104(%rbp), %rax
    movq    %rax, %r14

    /* Load C and scale by beta (scalar) */
    vmovsd  (%r15), %xmm4
    vmovsd  -136(%rbp), %xmm5
    vmovsd  -144(%rbp), %xmm6
    vmovsd  -152(%rbp), %xmm7
    vmulsd  -64(%rbp), %xmm4, %xmm4
    vmulsd  -64(%rbp), %xmm5, %xmm5
    vmulsd  -64(%rbp), %xmm6, %xmm6
    vmulsd  -64(%rbp), %xmm7, %xmm7

    /* K-loop */
    movq    -24(%rbp), %rcx
.L_k_loop_cleanup_col:
    vmovsd  (%r14), %xmm2
    addq    -80(%rbp), %r14       /* B_ptr += ldb */

    vmovsd  (%r8), %xmm3
    vmulsd  -56(%rbp), %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm4
    addq    $8, %r8

    vmovsd  (%r9), %xmm3
    vmulsd  -56(%rbp), %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm5
    addq    $8, %r9

    vmovsd  (%r10), %xmm3
    vmulsd  -56(%rbp), %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm6
    addq    $8, %r10

    vmovsd  (%r11), %xmm3
    vmulsd  -56(%rbp), %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm7
    addq    $8, %r11

    decq    %rcx
    jnz     .L_k_loop_cleanup_col

    /* Store C */
    vmovsd  %xmm4, (%r15)
    vmovsd  %xmm5, -136(%rbp)
    vmovsd  %xmm6, -144(%rbp)
    vmovsd  %xmm7, -152(%rbp)

    addq    $1, %r13
    jmp     .L_cleanup_cols_j

.L_cleanup_cols_next_i:
    addq    $4, %r12
    jmp     .L_cleanup_cols_i

/* === CLEANUP: Bottom rows (rem_rows x nj) === */
.L_cleanup_bottom_rows:
    movq    -120(%rbp), %r12      /* i = ni_aligned */
.L_cleanup_rows_i:
    cmpq    -8(%rbp), %r12        /* ni */
    jge     .L_done

    xorq    %r13, %r13            /* j = 0 */
.L_cleanup_rows_j:
    cmpq    -16(%rbp), %r13       /* nj */
    jge     .L_cleanup_rows_next_i

    /* Compute C[i,j] address */
    movq    %r12, %rax
    imulq   -88(%rbp), %rax       /* i * ldc */
    addq    -112(%rbp), %rax      /* C_base */
    movq    %r13, %rcx
    shlq    $3, %rcx              /* j*8 */
    addq    %rcx, %rax            /* C[i,j] */
    movq    %rax, %r15

    vmovsd  (%r15), %xmm4
    vmulsd  -64(%rbp), %xmm4, %xmm4
    xorpd   %xmm5, %xmm5          /* accumulator */

    /* K-loop */
    xorq    %rcx, %rcx            /* k = 0 */
.L_cleanup_rows_k:
    cmpq    -24(%rbp), %rcx       /* nk */
    jge     .L_cleanup_rows_k_done

    /* A[i,k] */
    movq    %r12, %rax
    imulq   -72(%rbp), %rax       /* i * lda */
    addq    -96(%rbp), %rax       /* A_base */
    addq    %rcx, %rax
    shlq    $3, %rax              /* byte offset */
    vmovsd  (%rax), %xmm6

    /* B[k,j] */
    movq    %rcx, %rax
    imulq   -80(%rbp), %rax       /* k * ldb */
    addq    -104(%rbp), %rax      /* B_base */
    movq    %r13, %rdx
    shlq    $3, %rdx              /* j*8 */
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm7

    vmulsd  -56(%rbp), %xmm6, %xmm6
    vfmadd231sd %xmm6, %xmm7, %xmm5

    addq    $1, %rcx
    jmp     .L_cleanup_rows_k
.L_cleanup_rows_k_done:
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15)

    addq    $1, %r13
    jmp     .L_cleanup_rows_j

.L_cleanup_rows_next_i:
    addq    $1, %r12
    jmp     .L_cleanup_rows_i

.L_done:
    /* Epilogue: restore callee-saved registers */
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
