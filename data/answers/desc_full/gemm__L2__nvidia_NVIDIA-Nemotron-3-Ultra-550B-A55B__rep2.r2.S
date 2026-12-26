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

    /* Load base pointers and dimensions into stack slots */
    movq    -40(%rbp), %rax       /* A_base */
    movq    %rax, -96(%rbp)
    movq    -48(%rbp), %rax       /* B_base */
    movq    %rax, -104(%rbp)
    movq    -32(%rbp), %rax       /* C_base */
    movq    %rax, -112(%rbp)

    /* Compute aligned limits */
    movq    -8(%rbp), %rax        /* ni */
    andq    $-4, %rax
    movq    %rax, -120(%rbp)      /* ni_aligned */
    movq    -16(%rbp), %rax       /* nj */
    andq    $-4, %rax
    movq    %rax, -128(%rbp)      /* nj_aligned */

    /* === MAIN LOOP: 4x4 tiles === */
    xorq    %rsi, %rsi            /* i = 0 */
.L_loop_i:
    cmpq    -120(%rbp), %rsi
    jge     .L_cleanup_rows

    xorq    %rdi, %rdi            /* j = 0 */
.L_loop_j:
    cmpq    -128(%rbp), %rdi
    jge     .L_end_j

    /* === FULL 4x4 TILE KERNEL === */
    /* Save outer loop counters on stack */
    movq    %rsi, -136(%rbp)      /* save i */
    movq    %rdi, -144(%rbp)      /* save j */

    /* Setup A pointers (4 rows) */
    movq    -136(%rbp), %rax      /* i */
    imulq   -72(%rbp), %rax       /* i * lda */
    addq    -96(%rbp), %rax       /* A_ptr0 = A_base + i*lda */
    movq    %rax, -152(%rbp)      /* A_ptr0 */
    addq    -72(%rbp), %rax       /* A_ptr1 */
    movq    %rax, -160(%rbp)
    addq    -72(%rbp), %rax       /* A_ptr2 */
    movq    %rax, -168(%rbp)
    addq    -72(%rbp), %rax       /* A_ptr3 */
    movq    %rax, -176(%rbp)

    /* Setup B pointer (column j) */
    movq    -144(%rbp), %rax      /* j */
    leaq    (%rax,%rax,0), %rax   /* j*8? Actually j*8 bytes */
    shlq    $3, %rax              /* j*8 */
    addq    -104(%rbp), %rax      /* B_ptr = B_base + j*8 */
    movq    %rax, -184(%rbp)      /* B_ptr */

    /* Setup C pointers (4 rows) */
    movq    -136(%rbp), %rax      /* i */
    imulq   -88(%rbp), %rax       /* i * ldc */
    addq    -112(%rbp), %rax      /* C_base + i*ldc */
    addq    -144(%rbp), %rax      /* + j*8? Wait: j is column index, need j*8 bytes */
    movq    -144(%rbp), %rcx
    shlq    $3, %rcx              /* j*8 */
    addq    %rcx, %rax            /* C_ptr0 */
    movq    %rax, -192(%rbp)      /* C_ptr0 */
    addq    -88(%rbp), %rax       /* C_ptr1 */
    movq    %rax, -200(%rbp)
    addq    -88(%rbp), %rax       /* C_ptr2 */
    movq    %rax, -208(%rbp)
    addq    -88(%rbp), %rax       /* C_ptr3 */
    movq    %rax, -216(%rbp)

    /* Load C tile and scale by beta */
    vmovupd -192(%rbp), %ymm4
    vmovupd -200(%rbp), %ymm5
    vmovupd -208(%rbp), %ymm6
    vmovupd -216(%rbp), %ymm7
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm7, %ymm7

    /* K-loop */
    movq    -24(%rbp), %rcx       /* k = nk */
.L_k_loop_4x4:
    /* Load B row (4 doubles) */
    vmovupd -184(%rbp), %ymm2

    /* Row 0 */
    vbroadcastsd -152(%rbp), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm4

    /* Row 1 */
    vbroadcastsd -160(%rbp), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm5

    /* Row 2 */
    vbroadcastsd -168(%rbp), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm6

    /* Row 3 */
    vbroadcastsd -176(%rbp), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm7

    /* Advance pointers */
    addq    $8, -152(%rbp)
    addq    $8, -160(%rbp)
    addq    $8, -168(%rbp)
    addq    $8, -176(%rbp)
    addq    -80(%rbp), -184(%rbp)     /* B_ptr += ldb */

    decq    %rcx
    jnz     .L_k_loop_4x4

    /* Store C tile */
    vmovupd %ymm4, -192(%rbp)
    vmovupd %ymm5, -200(%rbp)
    vmovupd %ymm6, -208(%rbp)
    vmovupd %ymm7, -216(%rbp)

    /* Restore outer loop counters */
    movq    -136(%rbp), %rsi        /* i */
    movq    -144(%rbp), %rdi        /* j */

    /* Next j tile */
    addq    $4, %rdi
    jmp     .L_loop_j

.L_end_j:
    addq    $4, %rsi
    jmp     .L_loop_i

/* === CLEANUP: Partial columns (4 x rem_cols) for aligned rows === */
.L_cleanup_rows:
    /* i from 0 to ni_aligned-1 step 4, j from nj_aligned to nj-1 */
    xorq    %rsi, %rsi              /* i = 0 */
.L_cleanup_cols_i:
    cmpq    -120(%rbp), %rsi
    jge     .L_cleanup_bottom_rows

    movq    -128(%rbp), %rdi        /* j = nj_aligned */
.L_cleanup_cols_j:
    cmpq    -16(%rbp), %rdi         /* nj */
    jge     .L_cleanup_cols_next_i

    /* Compute C[i:i+4, j] = beta*C + alpha*A*B[:,j] */
    /* Setup A pointers for 4 rows */
    movq    %rsi, %rax
    imulq   -72(%rbp), %rax
    addq    -96(%rbp), %rax         /* A_ptr0 */
    movq    %rax, -152(%rbp)
    addq    -72(%rbp), %rax         /* A_ptr1 */
    movq    %rax, -160(%rbp)
    addq    -72(%rbp), %rax         /* A_ptr2 */
    movq    %rax, -168(%rbp)
    addq    -72(%rbp), %rax         /* A_ptr3 */
    movq    %rax, -176(%rbp)

    /* Setup C pointers for 4 rows */
    movq    %rsi, %rax
    imulq   -88(%rbp), %rax
    addq    -112(%rbp), %rax
    movq    %rdi, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax              /* C_ptr0 */
    movq    %rax, -192(%rbp)
    addq    -88(%rbp), %rax         /* C_ptr1 */
    movq    %rax, -200(%rbp)
    addq    -88(%rbp), %rax         /* C_ptr2 */
    movq    %rax, -208(%rbp)
    addq    -88(%rbp), %rax         /* C_ptr3 */
    movq    %rax, -216(%rbp)

    /* Setup B pointer */
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    -104(%rbp), %rax        /* B_ptr */
    movq    %rax, -184(%rbp)

    /* Load C and scale by beta (scalar) */
    vmovsd  -192(%rbp), %xmm4
    vmovsd  -200(%rbp), %xmm5
    vmovsd  -208(%rbp), %xmm6
    vmovsd  -216(%rbp), %xmm7
    vmulsd  -64(%rbp), %xmm4, %xmm4
    vmulsd  -64(%rbp), %xmm5, %xmm5
    vmulsd  -64(%rbp), %xmm6, %xmm6
    vmulsd  -64(%rbp), %xmm7, %xmm7

    /* K-loop */
    movq    -24(%rbp), %rcx         /* k = nk */
.L_k_loop_cleanup_col:
    vmovsd  -184(%rbp), %xmm2       /* B[k,j] */
    addq    -80(%rbp), -184(%rbp)   /* B_ptr += ldb */

    vmovsd  -152(%rbp), %xmm3
    vmulsd  -56(%rbp), %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm4
    addq    $8, -152(%rbp)

    vmovsd  -160(%rbp), %xmm3
    vmulsd  -56(%rbp), %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm5
    addq    $8, -160(%rbp)

    vmovsd  -168(%rbp), %xmm3
    vmulsd  -56(%rbp), %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm6
    addq    $8, -168(%rbp)

    vmovsd  -176(%rbp), %xmm3
    vmulsd  -56(%rbp), %xmm3, %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm7
    addq    $8, -176(%rbp)

    decq    %rcx
    jnz     .L_k_loop_cleanup_col

    /* Store C */
    vmovsd  %xmm4, -192(%rbp)
    vmovsd  %xmm5, -200(%rbp)
    vmovsd  %xmm6, -208(%rbp)
    vmovsd  %xmm7, -216(%rbp)

    addq    $1, %rdi
    jmp     .L_cleanup_cols_j

.L_cleanup_cols_next_i:
    addq    $4, %rsi
    jmp     .L_cleanup_cols_i

/* === CLEANUP: Bottom rows (rem_rows x nj) === */
.L_cleanup_bottom_rows:
    movq    -120(%rbp), %rsi        /* i = ni_aligned */
.L_cleanup_rows_i:
    cmpq    -8(%rbp), %rsi          /* ni */
    jge     .L_done

    xorq    %rdi, %rdi              /* j = 0 */
.L_cleanup_rows_j:
    cmpq    -16(%rbp), %rdi         /* nj */
    jge     .L_cleanup_rows_next_i

    /* Scalar computation for C[i,j] */
    /* row_base = C_base + i*ldc */
    movq    %rsi, %rax
    imulq   -88(%rbp), %rax
    addq    -112(%rbp), %rax
    movq    %rdi, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax              /* C[i,j] address */
    movq    %rax, -192(%rbp)

    vmovsd  -192(%rbp), %xmm4
    vmulsd  -64(%rbp), %xmm4, %xmm4
    xorpd   %xmm5, %xmm5            /* accumulator */

    /* K-loop */
    movq    $0, %rcx                /* k = 0 */
.L_cleanup_rows_k:
    cmpq    -24(%rbp), %rcx         /* nk */
    jge     .L_cleanup_rows_k_done

    /* A[i,k] */
    movq    %rsi, %rax
    imulq   -72(%rbp), %rax
    addq    -96(%rbp), %rax
    addq    %rcx, %rax
    vmovsd  (%rax), %xmm6
    /* B[k,j] */
    movq    %rcx, %rax
    imulq   -80(%rbp), %rax
    addq    -104(%rbp), %rax
    addq    %rdi, %rax
    shlq    $3, %rax? Wait: j is column index, B is nk x nj row-major: B[k,j] at k*nj + j. So offset = k*ldb + j*8.
    /* We have ldb = nj*8 in bytes. So k*ldb + j*8. */
    movq    %rcx, %rax
    imulq   -80(%rbp), %rax         /* k * ldb */
    addq    -104(%rbp), %rax        /* B_base */
    movq    %rdi, %rdx
    shlq    $3, %rdx                /* j*8 */
    addq    %rdx, %rax
    vmovsd  (%rax), %xmm7

    vmulsd  -56(%rbp), %xmm6, %xmm6
    vfmadd231sd %xmm6, %xmm7, %xmm5

    addq    $1, %rcx
    jmp     .L_cleanup_rows_k
.L_cleanup_rows_k_done:
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, -192(%rbp)

    addq    $1, %rdi
    jmp     .L_cleanup_rows_j

.L_cleanup_rows_next_i:
    addq    $1, %rsi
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
