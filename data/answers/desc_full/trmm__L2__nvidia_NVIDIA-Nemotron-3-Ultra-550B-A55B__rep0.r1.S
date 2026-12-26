/* trmm.S
 * Computes B = alpha * A^T * B where A is m x m unit lower triangular
 * (only strictly lower part stored, diagonal implicitly 1) and B is m x n.
 * Both matrices stored row-major. B is overwritten.
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX2 instructions (no AVX-512, no FMA).
 */

    .text
    .globl trmm
    .type trmm, @function
trmm:
    /* Prologue: save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
     * Move to our fixed register assignment (r8-r15 are used for
     * values that live across the whole function).
     */
    movq    %rdi, %r8          // m
    movq    %rsi, %r9          // n
    movq    %rdx, %r10         // A_base
    movq    %rcx, %r11         // B_base

    /* Compute row strides in bytes */
    movq    %r8, %r12
    shlq    $3, %r12           // row_stride_A = m * 8
    movq    %r9, %r13
    shlq    $3, %r13           // row_stride_B = n * 8

    /* Initialize current row pointers (will be updated in loops) */
    movq    %r10, %r14         // A_row_ptr
    movq    %r11, %r15         // B_row_ptr

    /* Broadcast alpha to a YMM register for scaling */
    vbroadcastsd %xmm0, %ymm0  // ymm0 = [alpha, alpha, alpha, alpha]

    /*----------------------------------------------------------
     * Step 1: Scale entire matrix B by alpha (B <- alpha * B)
     *----------------------------------------------------------*/
    movq    %r8, %rax          // row counter = m
    movq    %r11, %rdi         // row pointer = B_base
scale_rows_loop:
    /* Process full 4-column chunks */
    movq    %r9, %rcx
    shrq    $2, %rcx           // n_chunks = n / 4
    xorq    %rsi, %rsi         // column byte offset = 0 (FIX: init before test)
    testq   %rcx, %rcx
    je      scale_remainder
scale_chunks_loop:
    vmovupd (%rdi, %rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi, %rsi)
    addq    $32, %rsi          // advance by 4*8 bytes
    decq    %rcx
    jne     scale_chunks_loop

scale_remainder:
    movq    %r9, %rcx
    andq    $3, %rcx           // remainder columns (0..3)
    testq   %rcx, %rcx
    je      scale_next_row
    /* rsi already points to first remainder column */
scale_scalar_loop:
    vmovsd  (%rdi, %rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi, %rsi)
    addq    $8, %rsi
    decq    %rcx
    jne     scale_scalar_loop

scale_next_row:
    addq    %r13, %rdi         // advance to next row (row_stride_B)
    decq    %rax
    jne     scale_rows_loop

    /*----------------------------------------------------------
     * Step 2: Main update B <- A^T * B (B already scaled)
     * Outer loop over column chunks (4 columns at a time),
     * middle loop over k = 0..m-1,
     * inner loop over i = 0..k-1.
     *----------------------------------------------------------*/
    movq    %r9, %rbx
    shrq    $2, %rbx           // chunk counter = n / 4
    xorq    %rsi, %rsi         // chunk byte offset = 0 (FIX: init before test)
    testq   %rbx, %rbx
    je      remainder_columns_main
    /* rsi = 0 here */

chunk_loop:
    /* Reset k-loop for this chunk */
    xorq    %rax, %rax         // k = 0
    movq    %r10, %r14         // A_row_ptr = A_base
    movq    %r11, %r15         // B_row_ptr = B_base

k_loop:
    /* bi0_base = B_base + chunk_offset (will become running B_i_ptr) */
    leaq    (%r11, %rsi), %rdi
    /* Load vBk = B[k][chunk] (4 doubles) */
    vmovupd (%r15, %rsi), %ymm0

    /* If k == 0, there are no i < k, skip inner loop */
    testq   %rax, %rax
    je      k_loop_next

    /* Inner loop over i = 0 .. k-1 */
    movq    %rax, %rcx         // i counter = k
    movq    %r14, %rdx         // A_ptr = start of A row k

i_loop:
    /* Load a = A[k][i] and broadcast to ymm1 */
    vbroadcastsd (%rdx), %ymm1
    /* Load vBi = B[i][chunk] */
    vmovupd (%rdi), %ymm2
    /* vBi += a * vBk  (using separate mul and add to avoid FMA) */
    vmulpd  %ymm0, %ymm1, %ymm1   // ymm1 = a * vBk
    vaddpd  %ymm1, %ymm2, %ymm2   // ymm2 = vBi + a*vBk
    /* Store updated vBi */
    vmovupd %ymm2, (%rdi)

    /* Advance pointers */
    addq    $8, %rdx           // next A element in row k
    addq    %r13, %rdi         // next row of B (row_stride_B)
    decq    %rcx
    jne     i_loop

k_loop_next:
    /* Advance to next k */
    addq    %r12, %r14         // A_row_ptr += row_stride_A
    addq    %r13, %r15         // B_row_ptr += row_stride_B
    incq    %rax
    cmpq    %r8, %rax
    jne     k_loop

    /* Next column chunk */
    addq    $32, %rsi          // chunk_offset += 32 bytes
    decq    %rbx
    jne     chunk_loop

    /*----------------------------------------------------------
     * Step 3: Handle remainder columns (1-3 columns) after
     * the last full 4-column chunk.
     *----------------------------------------------------------*/
remainder_columns_main:
    movq    %r9, %rcx
    andq    $3, %rcx           // number of remainder columns
    testq   %rcx, %rcx
    je      done_main
    movq    %rcx, %rdx         // remainder counter
    /* rsi already holds byte offset of first remainder column */

rem_col_loop:
    /* For each remainder column, run the same k/i loops scalar */
    xorq    %rax, %rax         // k = 0
    movq    %r10, %r14         // A_row_ptr = A_base
    movq    %r11, %r15         // B_row_ptr = B_base

rem_k_loop:
    /* Load Bk = B[k][col] (scalar) */
    vmovsd  (%r15, %rsi), %xmm0
    testq   %rax, %rax
    je      rem_k_loop_next

    movq    %rax, %rcx         // i counter = k
    movq    %r14, %rbx         // A_ptr = A_row_ptr
    leaq    (%r11, %rsi), %rdi // B_i_ptr = B_base + col_offset

rem_i_loop:
    vmovsd  (%rbx), %xmm1      // a = A[k][i]
    vmovsd  (%rdi), %xmm2      // Bi = B[i][col]
    vmulsd  %xmm0, %xmm1, %xmm1   // xmm1 = a * Bk
    vaddsd  %xmm1, %xmm2, %xmm2   // xmm2 = Bi + a*Bk
    vmovsd  %xmm2, (%rdi)         // store updated Bi

    addq    $8, %rbx
    addq    %r13, %rdi
    decq    %rcx
    jne     rem_i_loop

rem_k_loop_next:
    addq    %r12, %r14
    addq    %r13, %r15
    incq    %rax
    cmpq    %r8, %rax
    jne     rem_k_loop

    /* Next remainder column */
    addq    $8, %rsi
    decq    %rdx
    jne     rem_col_loop

done_main:
    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
