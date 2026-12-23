/* trmm.S - Compute B := alpha * A^T * B
 *
 * A is m x m unit lower triangular (row-major), only entries below diagonal used.
 * B is m x n (row-major), input and output.
 * Uses AVX2 for vectorization.
 */

    .text
    .globl  trmm
    .type   trmm, @function
    .align  16

trmm:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Broadcast alpha to ymm0 (xmm0 unchanged for scalar) */
    vbroadcastsd  %xmm0, %ymm0

    /* Move arguments to stable registers
     * rdi = m, rsi = n, rdx = A, rcx = B
     */
    movq    %rdx, %rbx        /* A base */
    movq    %rcx, %rbp        /* B base */
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */

    /* Compute strides in bytes: m8 = m*8, n8 = n*8 */
    movq    %r12, %r14
    shlq    $3, %r14          /* m8 */
    movq    %r13, %r15
    shlq    $3, %r15          /* n8 */

    /* Outer loop over i = 0 .. m-1 */
    xorq    %rdi, %rdi        /* i = 0 */

.loop_i:
    cmpq    %rdi, %r12
    jge     .end_i

    /* Compute B_ptr_row_i_base = B_base + i * n8 */
    movq    %rdi, %rax
    imulq   %r15, %rax        /* i * n8 */
    addq    %rbp, %rax
    movq    %rax, %r8         /* B_ptr_row_i_base */

    /* Compute A_ptr_start = A_base + (i+1)*m8 + i*8 */
    movq    %rdi, %rax
    imulq   %r14, %rax        /* i * m8 */
    addq    %rbx, %rax        /* A_base + i*m8 */
    addq    %r14, %rax        /* A_base + (i+1)*m8 */
    leaq    (%rax,%rdi,8), %r9   /* + i*8 */

    /* Compute Bk_row_base_start = B_ptr_row_i_base + n8 */
    movq    %r8, %r10
    addq    %r15, %r10        /* Bk_row_base for k=i+1 */

    /* Block loop over columns (16 columns = 4 YMM registers per iteration) */
    xorq    %rsi, %rsi        /* j = 0 */

.loop_blocks:
    /* Check if at least 16 columns remain */
    leaq    16(%rsi), %rax
    cmpq    %rax, %r13
    jg      .end_blocks

    /* Load initial accumulators from B[i][j..j+15] */
    vmovupd (%r8,%rsi,8), %ymm1
    vmovupd 32(%r8,%rsi,8), %ymm2
    vmovupd 64(%r8,%rsi,8), %ymm3
    vmovupd 96(%r8,%rsi,8), %ymm4

    /* Set up k-loop counter: m - i - 1 */
    movq    %r12, %r11
    subq    %rdi, %r11
    decq    %r11
    jle     .skip_k_loop_block

    /* Running pointers for k-loop */
    movq    %r9, %rax         /* A_ptr */
    movq    %r10, %rdx        /* Bk_row_base */

.k_loop_block:
    /* Broadcast A[k][i] */
    vbroadcastsd (%rax), %ymm5

    /* FMA for 4 chunks */
    vmovupd (%rdx,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm1

    vmovupd 32(%rdx,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm2

    vmovupd 64(%rdx,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm3

    vmovupd 96(%rdx,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm4

    /* Advance to next row */
    addq    %r14, %rax        /* A_ptr += m8 */
    addq    %r15, %rdx        /* Bk_row_base += n8 */

    decq    %r11
    jne     .k_loop_block

.skip_k_loop_block:
    /* Scale by alpha and store */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm1, (%r8,%rsi,8)
    vmovupd %ymm2, 32(%r8,%rsi,8)
    vmovupd %ymm3, 64(%r8,%rsi,8)
    vmovupd %ymm4, 96(%r8,%rsi,8)

    addq    $16, %rsi
    jmp     .loop_blocks

.end_blocks:
    /* Remainder: process columns in chunks of 4 */
.rem_loop_4:
    cmpq    %rsi, %r13
    jge     .rem_scalar

    leaq    4(%rsi), %rax
    cmpq    %rax, %r13
    jg      .rem_scalar

    /* Load 4 columns */
    vmovupd (%r8,%rsi,8), %ymm1

    /* Set up k-loop counter */
    movq    %r12, %r11
    subq    %rdi, %r11
    decq    %r11
    jle     .skip_k_loop_rem4

    /* Running pointers */
    movq    %r9, %rax
    movq    %r10, %rdx

.k_loop_rem4:
    vbroadcastsd (%rax), %ymm5
    vmovupd (%rdx,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm1
    addq    %r14, %rax
    addq    %r15, %rdx
    decq    %r11
    jne     .k_loop_rem4

.skip_k_loop_rem4:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .rem_loop_4

.rem_scalar:
    /* Process remaining 1-3 columns with scalar code */
.scalar_loop:
    cmpq    %rsi, %r13
    jge     .end_i

    vmovsd  (%r8,%rsi,8), %xmm1

    /* Set up k-loop counter */
    movq    %r12, %r11
    subq    %rdi, %r11
    decq    %r11
    jle     .skip_k_scalar

    /* Running pointers */
    movq    %r9, %rax
    movq    %r10, %rdx

.k_loop_scalar:
    vmovsd  (%rax), %xmm5
    vmovsd  (%rdx,%rsi,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    addq    %r14, %rax
    addq    %r15, %rdx
    decq    %r11
    jne     .k_loop_scalar

.skip_k_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rsi,8)
    incq    %rsi
    jmp     .scalar_loop

.end_i:
    incq    %rdi
    jmp     .loop_i

.end_function:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   trmm, .-trmm
