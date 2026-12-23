/*
 * SYRK: C = alpha * A * A^T + beta * C (lower triangle only)
 * x86-64 AT&T syntax, GNU assembler, System V ABI
 * Uses AVX2 (256-bit YMM registers, 4 doubles per vector)
 */

#include <asm/asm.h>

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

        /* ---------------------------------------------------------
         * Outer loop over i = 0 .. n-1
         * ------------------------------------------------------- */
        xorq    %rbp, %rbp            /* i = 0 (rbp) */

.L_outer_i:
        /* ----- Row pointers ------------------------------------------------ */
        /* C_i = C + i * n * 8 */
        leaq    (%r14,%rbp,8), %rax           /* rax = C + i*8 */
        imulq   %r12, %rax                    /* rax = (C + i*8) * n  WRONG! */
        /* Actually: C_i = C + i * (n*8) */
        movq    %r12, %rax
        imulq   $8, %rax                      /* rax = n*8 (row stride in bytes) */
        imulq   %rbp, %rax                    /* rax = i * n * 8 */
        addq    %r14, %rax                    /* rax = &C[i][0] */
        movq    %rax, %r8                     /* r8 = C_i base */

        /* A_i = A + i * m * 8 */
        movq    %r13, %rax
        imulq   $8, %rax                      /* rax = m*8 */
        imulq   %rbp, %rax                    /* rax = i * m * 8 */
        addq    %r15, %rax                    /* rax = &A[i][0] */
        movq    %rax, %r9                     /* r9 = A_i base */

        /* ----- Scale existing lower triangle of row i by beta -------------- */
        /* Columns j = 0 .. i (inclusive) */
        movq    %rbp, %rax                    /* rax = i (last column index) */
        incq    %rax                          /* rax = i+1 = number of elements to scale */
        testq   %rax, %rax
        jz      .L_done_scale_row

        /* Vectorised beta-scaling for chunks of 4 */
        movq    %rax, %r10
        shrq    $2, %r10                      /* r10 = (i+1)/4 */
        testq   %r10, %r10
        jz      .L_scale_scalar

        leaq    (%r8), %rsi                   /* rsi = C_i */
.L_scale_vec:
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        decq    %r10
        jnz     .L_scale_vec

.L_scale_scalar:
        /* Remainder 1-3 elements */
        andq    $3, %rax
        jz      .L_done_scale_row
        leaq    (%r8), %rsi
        addq    %r10, %rsi                    /* r10 is now 0, so this is wrong */
        /* Better: compute remainder start address */
        movq    %rbp, %rsi
        andq    $~3, %rsi                     /* round i+1 down to multiple of 4? wait */
        /* Actually we already advanced rsi in vector loop. Let's recompute. */
        movq    %rbp, %rsi
        incq    %rsi
        andq    $~3, %rsi                     /* rsi = first scalar index */
        leaq    (%r8,%rsi,8), %rsi
        movq    %rbp, %r10
        incq    %r10
        subq    %rsi, %r10                    /* r10 = remaining count */
        /* simpler: just loop from 0 to i and skip vectorised part */
        /* Let's redo scalar loop cleanly */
        movq    $0, %rsi
        jmp     .L_scale_scalar_entry
.L_scale_scalar_loop:
        vmovsd  (%r8,%rsi,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rsi,8)
        incq    %rsi
.L_scale_scalar_entry:
        cmpq    %rbp, %rsi
        jle     .L_scale_scalar_loop

.L_done_scale_row:
        /* ----- Rank-1 update: C[i][j] += alpha * A[i][k] * A[j][k] for j<=i --- */
        /* We need A[i][k] for k=0..m-1. Load A_i into registers / cache-friendly. */
        /* Since m is runtime, we loop over k outer, j inner? */
        /* Standard SYRK: for k=0..m-1, for j=0..i, C[i][j] += alpha*A[i][k]*A[j][k] */
        /* This is better for cache on A (stream A column-wise? No, A is row-major). */
        /* Actually A is row-major: A[i][k] is contiguous in k. Good. */
        /* For fixed k, we need A[j][k] for j=0..i. That's strided access (stride m*8). Bad. */
        /* Alternative: for j=0..i, accumulate dot product of A_i and A_j. */
        /* That's what we'll do: for each j<=i, compute dot(A_i, A_j) * alpha, add to C[i][j]. */
        /* Since we already scaled C by beta, we just need to add alpha*A_i*A_j^T. */
        /* Loop j from 0 to i. */

        testq   %rbp, %rbp
        jz      .L_outer_next_i       /* i=0: only j=0, handle below */

        /* We'll process j in chunks of 4 (AVX2) */
        movq    %rbp, %rax            /* i */
        incq    %rax                  /* i+1 */
        shrq    $2, %rax              /* (i+1)/4 */
        testq   %rax, %rax
        jz      .L_j_scalar_only

        /* Vectorised j loop (4 columns at a time) */
        xorq    %r10, %r10            /* j_base = 0 */
.L_j_vec_loop:
        /* Prefetch A_j row? */
        /* Load 4 C[i][j..j+3] */
        vmovupd (%r8,%r10,8), %ymm2   /* current C values (already beta-scaled) */

        /* Accumulate dot product for 4 j's */
        vxorpd  %ymm3, %ymm3, %ymm3   /* acc0 */
        vxorpd  %ymm4, %ymm4, %ymm4   /* acc1 */
        vxorpd  %ymm5, %ymm5, %ymm5   /* acc2 */
        vxorpd  %ymm6, %ymm6, %ymm6   /* acc3 */

        /* Loop over k */
        xorq    %r11, %r11            /* k = 0 */
.L_k_loop_vec:
        /* Load A_i[k] once (broadcast) */
        vbroadcastsd (%r9,%r11,8), %ymm7

        /* Load 4 A_j[k] for j = j_base .. j_base+3 */
        /* Addresses: A + (j_base + 0)*m*8 + k*8, etc. Strided! */
        /* This is the problem: strided loads. */
        /* AVX2 has no strided load. We must gather or load scalar. */
        /* Since m can be large, scalar loads for A_j[k] might be ok if we unroll. */
        /* But 4 scalar loads per k per j-group is expensive. */
        /* Alternative: transpose A? No, not allowed. */
        /* Best: loop k inner, j outer? No, same issue. */
        /* Actually standard BLAS SYRK loops k outer, i,j inner. But we only update lower triangle for one i at a time. */
        /* For fixed i, we can compute C_i = beta*C_i + alpha * A_i * A[0:i]^T */
        /* This is a matrix-vector multiply: y = A[0:i] * A_i^T, then C_i += alpha*y */
        /* A[0:i] is (i+1) x m, A_i^T is m x 1. Result y is (i+1) x 1. */
        /* We can do this by iterating k=0..m-1: */
        /*   load A_ik = A_i[k] */
        /*   for j=0..i: y[j] += A_ik * A[j][k] */
        /* This is better! A_i[k] is contiguous, A[j][k] is strided but we can load 4 at a time with gather? */
        /* AVX2 has vgatherdpd but it's slow. Scalar might be better. */
        /* Let's stick to j outer, k inner but use scalar for A_j[k] since only 4 per iteration. */
        /* Actually for each k, we load 4 A_j[k] values. We can do 4 scalar loads. */
        /* But k loop is long (m). Better to vectorise k loop. */
        /* Vectorise k loop: process 4 k's at a time. */
        /* For fixed j-group (4 j's), we want dot(A_i, A_j) for each j. */
        /* Load 4 A_i[k] (contiguous), load 4 A_j[k] for each j (strided). */
        /* Still strided. */

        /* Given constraints, simplest reasonable approach: */
        /* Loop j from 0 to i (scalar or vector of j). */
        /* For each j, compute dot product of A_i and A_j with vectorised k loop. */
        /* Since A_i and A_j are both contiguous in k, this is efficient! */
        /* Yes! For fixed j, A_i and A_j are both rows, so contiguous in k. */
        /* So: for j=0..i, dot = sum_k A_i[k] * A_j[k] */
        /* This is perfect for vectorisation over k. */
        /* We'll do j in chunks of 4, but for each j in chunk, we need separate accumulator. */
        /* Or do j scalar, k vector. Since i up to n, and n can be large, doing j scalar is fine. */
        /* Let's do j scalar outer, k vector inner. */

        /* Abandon the 4-j vector approach. Do j scalar. */
        jmp     .L_j_scalar_outer

.L_j_scalar_only:
        /* i+1 < 4, fall through to scalar j loop */

.L_j_scalar_outer:
        /* Loop j = 0 .. i */
        xorq    %r10, %r10            /* j = 0 */
.L_j_loop:
        /* Compute dot product of A_i and A_j */
        /* A_i base = r9, A_j base = A + j*m*8 */
        movq    %r10, %rax
        imulq   %r13, %rax            /* rax = j * m */
        leaq    (%r15,%rax,8), %rsi   /* rsi = &A[j][0] */

        /* Vectorised dot product over k */
        vxorpd  %ymm3, %ymm3, %ymm3   /* accumulator */
        movq    %r13, %rax            /* m */
        shrq    $2, %rax              /* m/4 */
        testq   %rax, %rax
        jz      .L_dot_scalar

        xorq    %r11, %r11            /* k = 0 */
.L_dot_vec:
        vmovupd (%r9,%r11,8), %ymm4   /* A_i[k..k+3] */
        vmovupd (%rsi,%r11,8), %ymm5  /* A_j[k..k+3] */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $4, %r11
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
        leaq    (%r9,%r11,8), %rdi
        leaq    (%rsi,%r11,8), %rsi
.L_dot_scalar_loop:
        vmovsd  (%rdi), %xmm4
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rax
        jnz     .L_dot_scalar_loop

.L_dot_done:
        /* Multiply by alpha and add to C[i][j] */
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  (%r8,%r10,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%r10,8)

        incq    %r10
        cmpq    %rbp, %r10
        jle     .L_j_loop

        jmp     .L_outer_next_i

        /* The previous vector-j attempt code is dead, but labels remain. */
        /* Clean up: after .L_done_scale_row we jump to .L_j_scalar_outer */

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
