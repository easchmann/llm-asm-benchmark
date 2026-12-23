/* trmm.S - AVX2 implementation of triangular matrix-matrix multiply
 *
 * void trmm(long m, long n, double alpha,
 *           const double *A, double *B)
 *
 * A is m×m unit lower triangular (row-major), B is m×n (row-major).
 * Computes B[i][j] = alpha * (B[i][j] + Σ_{k=i+1}^{m-1} A[k][i] * B[k][j])
 * for each i=0..m-1, j=0..n-1.
 */

#include <asm/asm.h>

.section .text
.global trmm
.type   trmm, @function
.align  32

trmm:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Argument copy & constant setup ---------- */
    movq    %rdi, %r12          /* R12 = m */
    movq    %rsi, %r13          /* R13 = n (will be reused for k_count) */
    movq    %rdx, %r14          /* R14 = A base */
    movq    %rcx, %r15          /* R15 = B base */

    vbroadcastsd  %xmm0, %ymm0  /* YMM0 = {alpha, alpha, alpha, alpha} */

    leaq    (%r12,%r12,4), %r11     /* R11 = m * 5? Wait, need m*8 */
    /* Actually: m8 = m * 8. Use lea with shift: */
    leaq    (%r12,%r12,2), %r11     /* R11 = m * 3? No. */
    /* Better: leaq 0(,%r12,8), %r11 */
    leaq    0(,%r12,8), %r11        /* R11 = m8 = m * 8 (row stride of A in bytes) */
    leaq    0(,%r13,8), %rdi        /* RDI = n8 = n * 8 (row stride of B in bytes) */

    movq    %r15, %r10          /* R10 = B_i = pointer to row i of B (starts at B) */

    /* A_k_i_start for i=0: A[1][0] = A + 1*m8 + 0*8 = A + m8 */
    leaq    (%r14,%r11), %r9    /* R9 = A_k_i_start = A + m8 */

    /* B_k_start_base for i=0: B[1] = B + 1*n8 = B + n8 */
    leaq    (%r15,%rdi), %rdx   /* RDX = B_k_start_base = B + n8 */

    xorq    %rbx, %rbx          /* RBX = i = 0 */

.outer_loop:
    /* ---------- Compute k_count = m - i - 1 ---------- */
    movq    %r12, %r13          /* R13 = m */
    subq    %rbx, %r13          /* R13 = m - i */
    decq    %r13                /* R13 = k_count = m - i - 1 */

    /* ---------- Vector loop: process 4 columns at a time (32 bytes) ---------- */
    /* Only enter if n8 >= 32 (i.e., n >= 4) */
    cmpq    $32, %rdi
    jl      .scalar_loop_entry  /* n < 4, skip vector loop entirely */

    xorq    %r8, %r8            /* R8 = j_bytes = 0 */
    /* Compute vector loop limit: n8 - 32 */
    movq    %rdi, %rax
    subq    $32, %rax           /* RAX = n8 - 32 (last valid j_bytes for vector loop) */

.vec_loop:
    /* Load B[i][j:j+3] into YMM1 */
    vmovupd (%r10,%r8), %ymm1

    /* Inner k-loop if k_count > 0 */
    testq   %r13, %r13
    jle     .vec_after_kloop

    movq    %r13, %rcx          /* RCX = k_count */
    movq    %r9, %rax           /* RAX = A_k_i_ptr (running pointer in A) */
    leaq    (%rdx,%r8), %rsi    /* RSI = B_k_ptr = B_k_start_base + j_bytes */

.k_loop_vec:
    vbroadcastsd  (%rax), %ymm2         /* Broadcast A[k][i] */
    vmovupd       (%rsi), %ymm3         /* Load B[k][j:j+3] */
    vfmadd231pd   %ymm2, %ymm3, %ymm1   /* YMM1 += YMM2 * YMM3 */
    addq          %r11, %rax            /* Next row in A: stride m8 */
    addq          %rdi, %rsi            /* Next row in B: stride n8 */
    decq          %rcx
    jnz           .k_loop_vec

.vec_after_kloop:
    /* Multiply by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Store result to B[i][j:j+3] */
    vmovupd %ymm1, (%r10,%r8)

    /* Next column chunk */
    addq    $32, %r8
    cmpq    %rax, %r8       /* Compare j_bytes with n8 - 32 */
    jle     .vec_loop

    /* ---------- Scalar remainder loop: handle remaining 1-3 columns ---------- */
.scalar_loop_entry:
    /* R8 already holds j_bytes (0 if vector loop skipped, or after last vector chunk) */
    /* Process while j_bytes < n8 */
.scalar_loop:
    cmpq    %rdi, %r8
    jge     .end_scalar_loop

    /* Load scalar B[i][j] */
    vmovsd  (%r10,%r8), %xmm1

    /* Inner k-loop if k_count > 0 */
    testq   %r13, %r13
    jle     .scalar_after_kloop

    movq    %r13, %rcx          /* RCX = k_count */
    movq    %r9, %rax           /* RAX = A_k_i_ptr */
    leaq    (%rdx,%r8), %rsi    /* RSI = B_k_ptr */

.k_loop_scalar:
    vmovsd      (%rax), %xmm2           /* Load A[k][i] */
    vmulsd      (%rsi), %xmm2, %xmm2    /* xmm2 = A[k][i] * B[k][j] */
    vaddsd      %xmm2, %xmm1, %xmm1     /* Accumulate */
    addq        %r11, %rax              /* Next row in A */
    addq        %rdi, %rsi              /* Next row in B */
    decq        %rcx
    jnz         .k_loop_scalar

.scalar_after_kloop:
    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm1, %xmm1
    /* Store result */
    vmovsd  %xmm1, (%r10,%r8)

    /* Next column */
    addq    $8, %r8
    jmp     .scalar_loop

.end_scalar_loop:
    /* ---------- Update running pointers for next i ---------- */
    /* B_i += n8 */
    addq    %rdi, %r10

    /* A_k_i_start += 8 + m8 (move to next column and next row) */
    addq    $8, %r9
    addq    %r11, %r9

    /* B_k_start_base += n8 */
    addq    %rdi, %rdx

    /* Increment i and loop */
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .outer_loop

    /* ---------- Epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
