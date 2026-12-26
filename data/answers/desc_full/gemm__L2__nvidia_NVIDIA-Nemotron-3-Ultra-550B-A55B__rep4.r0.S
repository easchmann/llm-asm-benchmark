/*
 * GEMM: C = alpha * A * B + beta * C
 * A: ni x nk (row-major)
 * B: nk x nj (row-major)
 * C: ni x nj (row-major, in/out)
 *
 * System V AMD64 ABI:
 *   RDI = ni, RSI = nj, RDX = nk
 *   XMM0 = alpha, XMM1 = beta
 *   RCX = C, R8 = A, R9 = B
 *
 * Uses AVX2/FMA instructions (ymm registers, vfmadd231pd, vbroadcastsd).
 * Vectorizes the inner loop over columns of C (j dimension, NR=4).
 * Handles arbitrary sizes with scalar remainder loops.
 */
.section .text
.align 16
.globl gemm
.type gemm, @function

gemm:
    /* Prologue: save callee-saved registers and set up stack frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp            /* 48 bytes pushed + 32 = 80, 16-byte aligned */

    /* Move integer arguments to callee-saved registers */
    movq    %rdi, %r12          /* %r12 = ni */
    movq    %rsi, %r13          /* %r13 = nj */
    movq    %rdx, %r14          /* %r14 = nk */
    movq    %rcx, %r15          /* %r15 = C */
    /* %r8 = A, %r9 = B (already in volatile regs, will copy when needed) */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm12         /* %ymm12 = alpha */
    vbroadcastsd  %xmm1, %ymm13         /* %ymm13 = beta  */

    /* Precompute row strides in bytes */
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r10                /* %r10 = C_row_stride = nj * 8 */
                                        /* %r10 = B_row_stride = nj * 8 */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r11                /* %r11 = A_row_stride = nk * 8 */

    /* Main loop over rows of C (i = 0 .. ni-1) */
    xorq    %rbp, %rbp                /* %rbp = i */
.L_i_loop:
    cmpq    %r12, %rbp
    jge     .L_end

    /* Base pointers for current row i */
    /* C_row_base = C + i * C_row_stride */
    imulq   %r10, %rbp, %rsi
    addq    %r15, %rsi                /* %rsi = C_row_base */
    /* A_row_base = A + i * A_row_stride */
    imulq   %r11, %rbp, %rdi
    addq    %r8, %rdi                 /* %rdi = A_row_base */

    /* Loop over columns of C in chunks of 4 (j = 0 .. nj-4) */
    xorq    %rbx, %rbx                /* %rbx = j */
.L_j_loop:
    leaq    4(%rbx), %rax
    cmpq    %r13, %rax
    jg      .L_j_fringe               /* Handle remainder columns */

    /* Pointers for current 4-column block */
    leaq    (%rsi,%rbx,8), %rdx       /* %rdx = C_ptr = C_row_base + j*8 */
    leaq    (%r9,%rbx,8), %r8         /* %r8  = B_col_base = B + j*8 */

    /* Load C[i, j:j+4] and scale by beta */
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0      /* %ymm0 = beta * C */

    /* Inner loop over k (0 .. nk-1) */
    xorq    %rcx, %rcx                /* %rcx = k */
.L_k_loop:
    cmpq    %r14, %rcx
    jge     .L_k_end

    /* Load B[k, j:j+4], scale by alpha */
    vmovupd (%r8), %ymm4
    vmulpd  %ymm12, %ymm4, %ymm4      /* %ymm4 = alpha * B[k, j:j+4] */

    /* Broadcast A[i, k] and FMA */
    vbroadcastsd (%rdi,%rcx,8), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0   /* C += A[i,k] * (alpha*B) */

    /* Next row of B (stride nj*8) */
    addq    %r10, %r8
    incq    %rcx
    jmp     .L_k_loop
.L_k_end:

    /* Store result */
    vmovupd %ymm0, (%rdx)

    addq    $4, %rbx
    jmp     .L_j_loop

    /* Remainder columns (1, 2, or 3) for current row i */
.L_j_fringe:
    movq    %rbx, %rcx                /* %rcx = j */
.L_j_fringe_loop:
    cmpq    %r13, %rcx
    jge     .L_j_fringe_end

    leaq    (%rsi,%rcx,8), %rdx       /* C_ptr */
    leaq    (%r9,%rcx,8), %r8         /* B_col_base */

    movsd   (%rdx), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0      /* beta * C */

    xorq    %rax, %rax                /* k */
.L_k_fringe_loop:
    cmpq    %r14, %rax
    jge     .L_k_fringe_end

    movsd   (%r8), %xmm4
    vmulsd  %xmm12, %xmm4, %xmm4      /* alpha * B[k,j] */

    movsd   (%rdi,%rax,8), %xmm5      /* A[i,k] */
    vfmadd231sd %xmm5, %xmm4, %xmm0   /* C += A*B */

    addq    %r10, %r8                 /* next row of B */
    incq    %rax
    jmp     .L_k_fringe_loop
.L_k_fringe_end:

    movsd   %xmm0, (%rdx)

    incq    %rcx
    jmp     .L_j_fringe_loop
.L_j_fringe_end:

    /* Next row */
    incq    %rbp
    jmp     .L_i_loop

.L_end:
    /* Epilogue */
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
