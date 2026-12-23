.globl mm3
.type mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B)*(C*D) using E and F as scratch.
 * Row-major storage.
 * Uses AVX2 vectorization: 4 doubles per vector.
 */

.macro MATMUL ROWS, COLS, INNER, A, B, C
    /*  C = \A * \B
     *  \A: \ROWS x \INNER
     *  \B: \INNER x \COLS
     *  \C: \ROWS x \COLS (output, initialized to zero)
     *  All sizes are in registers.
     */

    /* outer loop, i = 0 */
    xorq %r10, %r10
.Lrow_start_\@:
    cmpq %r10, \ROWS
    jle .Lrow_end_\@

    /* compute A_row = \A + i * INNER * 8 */
    movq \A, %r13
    movq %r10, %rax
    imulq \INNER, %rax
    shlq $3, %rax
    addq %rax, %r13

    /* compute C_row = \C + i * COLS * 8 */
    movq \C, %r14
    movq %r10, %rax
    imulq \COLS, %rax
    shlq $3, %rax
    addq %rax, %r14

    /* zero out C_row */
    vxorps %ymm0, %ymm0, %ymm0
    xorq %r11, %r11
.Lzero_start_\@:
    cmpq %r11, \COLS
    jle .Lzero_end_\@

    movq \COLS, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .Lzero_scalar_\@

    vmovupd %ymm0, (%r14, %r11, 8)
    addq $4, %r11
    jmp .Lzero_start_\@

.Lzero_scalar_\@:
    movsd %xmm0, (%r14, %r11, 8)
    incq %r11
    jmp .Lzero_start_\@

.Lzero_end_\@:

    /* inner loop over shared dimension */
    xorq %r12, %r12
.Linner_start_\@:
    cmpq %r12, \INNER
    jle .Linner_end_\@

    /* broadcast A[i][k] to ymm1 */
    vbroadcastsd (%r13, %r12, 8), %ymm1

    /* compute B_row = \B + k * COLS * 8 */
    movq \B, %r15
    movq %r12, %rax
    imulq \COLS, %rax
    shlq $3, %rax
    addq %rax, %r15

    /* column loop, j = 0 */
    xorq %r11, %r11
.Lcol_start_\@:
    cmpq %r11, \COLS
    jle .Lcol_end_\@

    movq \COLS, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .Lcol_scalar_\@

    /* 4 doubles at a time */
    vmovupd (%r15, %r11, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r14, %r11, 8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14, %r11, 8)
    addq $4, %r11
    jmp .Lcol_start_\@

.Lcol_scalar_\@:
    /* single double */
    movsd (%r15, %r11, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r14, %r11, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r14, %r11, 8)
    incq %r11
    jmp .Lcol_start_\@

.Lcol_end_\@:

    incq %r12
    jmp .Linner_start_\@
.Linner_end_\@:

    incq %r10
    jmp .Lrow_start_\@
.Lrow_end_\@:
.endm

mm3:
    /* preserve callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* allocate space for local copies */
    subq $56, %rsp

    /* store dimensions */
    movq %rdi, 0(%rsp)   /* ni */
    movq %rsi, 8(%rsp)   /* nj */
    movq %rdx, 16(%rsp)  /* nk */
    movq %rcx, 24(%rsp)  /* nl */
    movq %r8, 32(%rsp)   /* nm */

    /* store E pointer */
    movq %r9, 40(%rsp)

    /* ---------- E = A * B ---------- */
    movq 0(%rsp), %rdi   /* rows = ni */
    movq 8(%rsp), %rsi   /* cols = nj */
    movq 16(%rsp), %rdx  /* inner = nk */
    movq 112(%rsp), %r8  /* A */
    movq 120(%rsp), %r9  /* B */
    movq 40(%rsp), %rbx  /* C = E */
    MATMUL rdi, rsi, rdx, r8, r9, rbx

    /* ---------- F = C * D ---------- */
    movq 8(%rsp), %rdi   /* rows = nj */
    movq 24(%rsp), %rsi  /* cols = nl */
    movq 32(%rsp), %rdx  /* inner = nm */
    movq 136(%rsp), %r8  /* C */
    movq 144(%rsp), %r9  /* D */
    movq 128(%rsp), %rax /* F */
    movq %rax, 48(%rsp)  /* save F pointer */
    movq %rax, %rbx      /* output = F */
    MATMUL rdi, rsi, rdx, r8, r9, rbx

    /* ---------- G = E * F ---------- */
    movq 0(%rsp), %rdi   /* rows = ni */
    movq 24(%rsp), %rsi  /* cols = nl */
    movq 8(%rsp), %rdx   /* inner = nj */
    movq 40(%rsp), %r8   /* E */
    movq 48(%rsp), %r9   /* F */
    movq 152(%rsp), %rbx /* G */
    MATMUL rdi, rsi, rdx, r8, r9, rbx

    /* clear upper parts of YMM registers */
    vzeroupper

    /* restore stack and registers */
    addq $56, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
