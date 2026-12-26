/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * x1[i] += sum_j A[i*n+j] * y_1[j]
 * x2[i] += sum_j A[j*n+i] * y_2[j]
 *
 * System V AMD64 ABI:
 *   RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
 */
.section .text
.balign 16
.globl mvt
.type   mvt, @function

mvt:
    /* ---------- prologue : save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- move arguments to callee-saved registers -------- */
    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = x1 */
    movq    %rdx, %r14          /* r14 = x2 */
    movq    %rcx, %r15          /* r15 = y_1 */
    movq    %r8,  %rbx          /* rbx = y_2 */
    movq    %r9,  %rbp          /* rbp = A (base) */

    /* r10 = row stride in bytes = n * 8 */
    movq    %r12, %r10
    shlq    $3, %r10            /* r10 = n*8 */

    /* r11 = max byte offset for a vector iteration = n*8 - 32 */
    movq    %r10, %r11
    subq    $32, %r11           /* r11 = n*8 - 32 (negative if n < 4) */

    /* ============================================================
     *  FIRST LOOP :  x1[i] += Σ_j A[i*n+j] * y_1[j]   (row-wise)
     * ============================================================ */
    xorq    %rax, %rax          /* i = 0 */
    movq    %r13, %rdx          /* rdx = &x1[i] */
    movq    %rbp, %rsi          /* rsi = &A[i*n] */

.loop_i:
    /* scalar accumulator = x1[i] */
    vmovsd  (%rdx), %xmm3

    /* vector accumulator = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* inner loop over j, vectorised by 4 */
    xorq    %rcx, %rcx          /* byte offset j*8 */

    /* vector loop: runs while rcx <= r11 (i.e. j <= n-4) */
    testq   %r11, %r11
    js      .scalar_j           /* n < 4 -> skip vector loop */

.vector_j:
    vmovupd (%r15,%rcx), %ymm1          /* load 4 y_1 */
    vmovupd (%rsi,%rcx), %ymm2          /* load 4 A[i][j..j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0     /* ymm0 += ymm1 * ymm2 */
    addq    $32, %rcx
    cmpq    %r11, %rcx
    jbe     .vector_j

    /* horizontal reduction of ymm0 (4 doubles) into xmm3 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3

.scalar_j:
    /* remainder loop for j = vector_end .. n-1 */
    cmpq    %r10, %rcx          /* rcx >= n*8 ? */
    jge     .store_x1

.scalar_j_loop:
    vmovsd  (%r15,%rcx), %xmm4          /* y_1[j] */
    vmovsd  (%rsi,%rcx), %xmm5          /* A[i*n+j] */
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    addq    $8, %rcx
    cmpq    %r10, %rcx
    jl      .scalar_j_loop

.store_x1:
    vmovsd  %xmm3, (%rdx)               /* store x1[i] */

    /* advance to next row */
    addq    $8, %rdx                    /* x1++ */
    addq    %r10, %rsi                  /* A += n*8 */
    incq    %rax
    cmpq    %r12, %rax
    jl      .loop_i

    /* ============================================================
     *  SECOND LOOP : x2[i] += Σ_j A[j*n+i] * y_2[j]  (column-wise)
     *  Reordered as: for j: for i: x2[i] += A[j*n+i] * y_2[j]
     *  Inner loop now accesses A row-wise and x2 contiguously.
     * ============================================================ */
    xorq    %rax, %rax          /* j = 0 */
    movq    %rbp, %rsi          /* rsi = &A[j*n] */

.loop_j:
    /* broadcast y_2[j] to ymm4 */
    vmovsd  (%rbx,%rax,8), %xmm5
    vbroadcastsd %xmm5, %ymm4

    xorq    %rcx, %rcx          /* byte offset i*8 */

    /* vector loop: runs while rcx <= r11 */
    testq   %r11, %r11
    js      .scalar_i           /* n < 4 */

.vector_i:
    vmovupd (%r14,%rcx), %ymm0          /* load 4 x2 */
    vmovupd (%rsi,%rcx), %ymm1          /* load 4 A[j][i..i+3] */
    vfmadd231pd %ymm4, %ymm1, %ymm0     /* ymm0 += ymm4 * ymm1 */
    vmovupd %ymm0, (%r14,%rcx)          /* store 4 x2 */
    addq    $32, %rcx
    cmpq    %r11, %rcx
    jbe     .vector_i

.scalar_i:
    cmpq    %r10, %rcx
    jge     .next_j

.scalar_i_loop:
    vmovsd  (%r14,%rcx), %xmm0          /* x2[i] */
    vmovsd  (%rsi,%rcx), %xmm1          /* A[j*n+i] */
    vmulsd  %xmm5, %xmm1, %xmm1         /* * y_2[j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rcx)          /* store x2[i] */
    addq    $8, %rcx
    cmpq    %r10, %rcx
    jl      .scalar_i_loop

.next_j:
    incq    %rax
    addq    %r10, %rsi                  /* next row of A */
    cmpq    %r12, %rax
    jl      .loop_j

    /* ---------- epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
