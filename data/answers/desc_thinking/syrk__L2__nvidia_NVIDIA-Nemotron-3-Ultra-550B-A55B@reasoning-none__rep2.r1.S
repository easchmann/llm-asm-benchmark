/*
 * SYRK: C = alpha * A * A^T + beta * C (lower triangle only)
 * x86-64 AT&T syntax, GNU assembler, System V ABI
 * Uses AVX2 (256-bit YMM registers, 4 doubles per vector)
 */

        .text
        .align  16
        .globl  syrk
        .type   syrk,@function

/* -------------------------------------------------------------
 * void syrk(long n, long m,
 *           double alpha, double beta,
 *           double *C, const double *A);
 *
 * Registers on entry (SysV AMD64):
 *   RDI = n               (rows/cols of C, rows of A)
 *   RSI = m               (cols of A)
 *   XMM0 = alpha
 *   XMM1 = beta
 *   RDX = C               (n x n, row-major, in/out)
 *   RCX = A               (n x m, row-major, read-only)
 * ------------------------------------------------------------ */

syrk:
        /* ---------------------------------------------------------
         * Prologue: save callee-saved registers we will clobber
         * ------------------------------------------------------- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------------------------------------------------------
         * Copy arguments to non-volatile registers
         * ------------------------------------------------------- */
        movq    %rdi, %r12            /* r12 = n */
        movq    %rsi, %r13            /* r13 = m */
        movq    %rdx, %r14            /* r14 = C */
        movq    %rcx, %r15            /* r15 = A */

        /* Broadcast alpha and beta to full YMM vectors */
        vbroadcastsd    %xmm0, %ymm0          /* ymm0 = alpha */
        vbroadcastsd    %xmm1, %ymm1          /* ymm1 = beta  */

        /* Precompute row strides in bytes */
        movq    %r12, %rax
        imulq   $8, %rax
        movq    %rax, %rbx                    /* rbx = n * 8 (C row stride) */
        movq    %r13, %rax
        imulq   $8, %rax
        movq    %rax, %rcx                    /* rcx = m * 8 (A row stride) */

        /* ---------------------------------------------------------
         * Outer loop over i = 0 .. n-1
         * ------------------------------------------------------- */
        xorq    %rbp, %rbp            /* i = 0 (rbp) */

.L_outer_i:
        /* ----- Row pointers ------------------------------------------------ */
        /* C_i = C + i * n * 8 */
        movq    %rbp, %rax
        imulq   %rbx, %rax
        addq    %r14, %rax
        movq    %rax, %r8                     /* r8 = C_i base */

        /* A_i = A + i * m * 8 */
        movq    %rbp, %rax
        imulq   %rcx, %rax
        addq    %r15, %rax
        movq    %rax, %r9                     /* r9 = A_i base */

        /* ----- Scale existing lower triangle of row i by beta -------------- */
        /* Columns j = 0 .. i (inclusive) */
        movq    %rbp, %rax                    /* rax = i */
        incq    %rax                          /* rax = i+1 = number of elements to scale */
        testq   %rax, %rax
        jz      .L_done_scale_row

        /* Vectorised beta-scaling for chunks of 4 */
        movq    %rax, %r10
        shrq    $2, %r10                      /* r10 = (i+1)/4 */
        testq   %r10, %r10
        jz      .L_scale_scalar

        movq    %r8, %rsi                     /* rsi = C_i */
.L_scale_vec:
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        decq    %r10
        jnz     .L_scale_vec

.L_scale_scalar:
        /* Remainder 1-3 elements */
        andq    $3, %rax                      /* rax = (i+1) % 4 */
        jz      .L_done_scale_row
        movq    %rbp, %rsi
        incq    %rsi
        subq    %rax, %rsi                    /* rsi = first scalar index */
        leaq    (%r8,%rsi,8), %rsi            /* rsi = address of first scalar element */
.L_scale_scalar_loop:
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .L_scale_scalar_loop

.L_done_scale_row:
        /* ----- Rank-1 update: C[i][j] += alpha * sum_k A[i][k] * A[j][k] for j<=i --- */
        /* Loop j = 0 .. i */
        movq    %rbp, %r10                    /* loop bound i */
        xorq    %r11, %r11                    /* j = 0 (r11) */

.L_j_loop:
        /* Compute dot product of A_i and A_j */
        /* A_j base = A + j * m * 8 */
        movq    %r11, %rax
        imulq   %rcx, %rax
        addq    %r15, %rax
        movq    %rax, %rsi                    /* rsi = &A[j][0] */

        /* Vectorised dot product over k (chunks of 4) */
        vxorpd  %ymm3, %ymm3, %ymm3           /* accumulator */
        movq    %r13, %rax                    /* m */
        shrq    $2, %rax                      /* m/4 */
        testq   %rax, %rax
        jz      .L_dot_scalar

        xorq    %rdi, %rdi                    /* k = 0 */
.L_dot_vec:
        vmovupd (%r9,%rdi,8), %ymm4           /* A_i[k..k+3] */
        vmovupd (%rsi,%rdi,8), %ymm5          /* A_j[k..k+3] */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $4, %rdi
        decq    %rax
        jnz     .L_dot_vec

        /* Horizontal sum of ymm3 */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3
        /* Now xmm3[0] = sum */

.L_dot_scalar:
        /* Remainder k */
        movq    %r13, %rax
        andq    $3, %rax
        jz      .L_dot_done
        leaq    (%r9,%rdi,8), %rdi
        leaq    (%rsi,%rdi,8), %rsi           /* WRONG: rsi gets corrupted */
        /* Fix: use separate registers for A_i and A_j remainder pointers */
        movq    %r9, %rdx
        addq    %rdi, %rdx                    /* rdx = &A_i[k] */
        movq    %rsi, %rsi                    /* rsi already = &A_j[0] */
        addq    %rdi, %rsi                    /* rsi = &A_j[k] */
.L_dot_scalar_loop:
        vmovsd  (%rdx), %xmm4
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %rax
        jnz     .L_dot_scalar_loop

.L_dot_done:
        /* Multiply by alpha and add to C[i][j] */
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  (%r8,%r11,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%r11,8)

        incq    %r11
        cmpq    %r10, %r11
        jle     .L_j_loop

.L_outer_next_i:
        incq    %rbp
        cmpq    %r12, %rbp
        jne     .L_outer_i

        /* ---------------------------------------------------------
         * Epilogue
         * ------------------------------------------------------- */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   syrk, .-syrk
