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
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Broadcast alpha to ymm0 */
    vbroadcastsd  %xmm0, %ymm0

    /* Move arguments to stable registers
     * rdi = m, rsi = n, rdx = A, rcx = B
     * Alpha already in xmm0/ymm0
     */
    movq    %rdi, %r10        /* m */
    movq    %rsi, %r11        /* n */
    movq    %rdx, %r9         /* A base */
    movq    %rcx, %r8         /* B base */

    /* Compute strides in bytes: m8 = m*8, n8 = n*8 */
    movq    %r10, %rax
    shlq    $3, %rax          /* m8 */
    movq    %r11, %rdx
    shlq    $3, %rdx          /* n8 */

    /* Outer loop over i = 0 .. m-1 */
    xorq    %rdi, %rdi        /* i = 0 */

.loop_i:
    cmpq    %rdi, %r10
    jge     .end_i

    /* Compute B_ptr_row_i_base = B_base + i * n8 */
    movq    %rdi, %rcx
    imulq   %rdx, %rcx        /* i * n8 */
    addq    %r8, %rcx         /* B_ptr_row_i_base */

    /* Compute A_ptr_start = A_base + i*8 + (i+1)*m8 */
    movq    %rdi, %r12
    imulq   %rax, %r12        /* i * m8 */
    addq    %r9, %r12         /* A_base + i*m8 */
    addq    %rax, %r12        /* A_base + (i+1)*m8 */
    leaq    (%r12,%rdi,8), %r12   /* + i*8 */

    /* Compute Bk_row_base_start = B_ptr_row_i_base + n8 */
    movq    %rcx, %r13
    addq    %rdx, %r13        /* Bk_row_base for k=i+1 */

    /* Save start pointers for reuse in each block */
    movq    %r12, %r14        /* A_ptr_start */
    movq    %r13, %r15        /* Bk_row_base_start */

    /* Block loop over columns (16 columns = 4 YMM registers per iteration) */
    xorq    %rsi, %rsi        /* j = 0 */

.loop_blocks:
    /* Check if at least 16 columns remain */
    leaq    16(%rsi), %rax
    cmpq    %rax, %r11
    jg      .end_blocks

    /* Load initial accumulators from B[i][j..j+15] */
    vmovupd (%rcx,%rsi,8), %ymm1
    vmovupd 32(%rcx,%rsi,8), %ymm2
    vmovupd 64(%rcx,%rsi,8), %ymm3
    vmovupd 96(%rcx,%rsi,8), %ymm4

    /* Save B_ptr_row_i_base (in rcx) and set up k-loop counter */
    pushq   %rcx
    movq    %r10, %rcx
    subq    %rdi, %rcx
    decq    %rcx              /* rcx = m - i - 1 */
    jle     .skip_k_loop_block

    /* Reset running pointers for k-loop */
    movq    %r14, %r12        /* A_ptr */
    movq    %r15, %r13        /* Bk_row_base */

.k_loop_block:
    /* Broadcast A[k][i] */
    vbroadcastsd (%r12), %ymm5

    /* FMA for 4 chunks */
    vmovupd (%r13,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm1

    vmovupd 32(%r13,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm2

    vmovupd 64(%r13,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm3

    vmovupd 96(%r13,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm4

    /* Advance to next row */
    addq    %rax, %r12        /* A_ptr += m8 */
    addq    %rdx, %r13        /* Bk_row_base += n8 */

    decq    %rcx
    jne     .k_loop_block

.skip_k_loop_block:
    popq    %rcx              /* restore B_ptr_row_i_base */

    /* Scale by alpha and store */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm1, (%rcx,%rsi,8)
    vmovupd %ymm2, 32(%rcx,%rsi,8)
    vmovupd %ymm3, 64(%rcx,%rsi,8)
    vmovupd %ymm4, 96(%rcx,%rsi,8)

    addq    $16, %rsi
    jmp     .loop_blocks

.end_blocks:
    /* Remainder: process columns in chunks of 4 */
.rem_loop_4:
    cmpq    %rsi, %r11
    jge     .rem_scalar

    leaq    4(%rsi), %rax
    cmpq    %rax, %r11
    jg      .rem_scalar

    /* Load 4 columns */
    vmovupd (%rcx,%rsi,8), %ymm1

    pushq   %rcx
    movq    %r14, %r12
    movq    %r15, %r13
    movq    %r10, %rcx
    subq    %rdi, %rcx
    decq    %rcx
    jle     .skip_k_loop_rem4

.k_loop_rem4:
    vbroadcastsd (%r12), %ymm5
    vmovupd (%r13,%rsi,8), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm1
    addq    %rax, %r12
    addq    %rdx, %r13
    decq    %rcx
    jne     .k_loop_rem4

.skip_k_loop_rem4:
    popq    %rcx
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rsi,8)
    addq    $4, %rsi
    jmp     .rem_loop_4

.rem_scalar:
    /* Process remaining 1-3 columns with scalar code */
.scalar_loop:
    cmpq    %rsi, %r11
    jge     .end_i

    vmovsd  (%rcx,%rsi,8), %xmm1
    pushq   %rcx
    movq    %r14, %r12
    movq    %r15, %r13
    movq    %r10, %rcx
    subq    %rdi, %rcx
    decq    %rcx
    jle     .skip_k_scalar

.k_loop_scalar:
    vmovsd  (%r12), %xmm5
    vmovsd  (%r13,%rsi,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    addq    %rax, %r12
    addq    %rdx, %r13
    decq    %rcx
    jne     .k_loop_scalar

.skip_k_scalar:
    popq    %rcx
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rsi,8)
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
    ret

    .size   trmm, .-trmm
