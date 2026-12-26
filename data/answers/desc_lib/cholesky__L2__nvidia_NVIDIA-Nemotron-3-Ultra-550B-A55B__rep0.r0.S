.text
.globl cholesky
.type cholesky, @function
cholesky:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = n, rsi = A */
    movq    %rdi, %r12            /* r12 = n */
    movq    %rsi, %r13            /* r13 = A (base pointer) */
    movq    %rsi, %r14            /* r14 = row_k_ptr (starts at row 0) */
    xorq    %rbx, %rbx            /* rbx = k = 0 */

    /* Compute n8 = n * 8 (bytes per row) */
    movq    %r12, %r15
    shlq    $3, %r15              /* r15 = n * 8 */

outer_loop:
    cmpq    %rbx, %r12
    jge     success               /* if k >= n, done */

    /* ----------------------------------------------------------------
     * Compute diagonal element L[k][k] = sqrt(A[k][k] - sum_{j<k} L[k][j]^2)
     * ---------------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0   /* vector accumulator = 0 */
    xorq    %rdx, %rdx            /* j = 0 */

    /* Vectorized part for j = 0 .. k-1 (step 4) */
    movq    %rbx, %rax
    andq    $-4, %rax             /* rax = k rounded down to multiple of 4 */
    cmpq    %rax, %rdx
    jge     diag_scalar_start

diag_vector_loop:
    vmovupd (%r14,%rdx,8), %ymm1  /* load 4 doubles from row k */
    vmulpd  %ymm1, %ymm1, %ymm1   /* square */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      diag_vector_loop

diag_scalar_start:
    /* Horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   /* xmm0 = scalar sum */

    /* Scalar remainder loop */
diag_scalar_loop:
    cmpq    %rdx, %rbx
    jle     diag_done
    vmovsd  (%r14,%rdx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     diag_scalar_loop

diag_done:
    /* Load A[k][k] */
    vmovsd  (%r14,%rbx,8), %xmm1
    /* Subtract sum of squares */
    vsubsd  %xmm0, %xmm1, %xmm1
    /* Check positive definiteness: diag <= 0 ? */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    jbe     not_positive_definite

    /* Compute sqrt and store back to diagonal */
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rbx,8)
    vmovsd  %xmm1, %xmm5          /* save diagonal L[k][k] in xmm5 for division */

    /* ----------------------------------------------------------------
     * Update column k for rows i = k+1 .. n-1
     * L[i][k] = (A[i][k] - sum_{j<k} L[i][j]*L[k][j]) / L[k][k]
     * ---------------------------------------------------------------- */
    /* row_i_ptr = row_k_ptr + n8 (first row below diagonal) */
    leaq    (%r14,%r15), %rbp
    /* Number of rows to process: n - k - 1 */
    movq    %r12, %rcx
    subq    %rbx, %rcx
    decq    %rcx
    jle     column_done

column_loop:
    /* Dot product of row_i[0..k-1] and row_k[0..k-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx
    movq    %rbx, %rax
    andq    $-4, %rax
    cmpq    %rax, %rdx
    jge     col_scalar_start

col_vector_loop:
    vmovupd (%rbp,%rdx,8), %ymm1  /* row i */
    vmovupd (%r14,%rdx,8), %ymm2  /* row k */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      col_vector_loop

col_scalar_start:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

col_scalar_loop:
    cmpq    %rdx, %rbx
    jle     col_dot_done
    vmovsd  (%rbp,%rdx,8), %xmm1
    vmovsd  (%r14,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     col_scalar_loop

col_dot_done:
    /* Load A[i][k] */
    vmovsd  (%rbp,%rbx,8), %xmm1
    /* Subtract dot product */
    vsubsd  %xmm0, %xmm1, %xmm1
    /* Divide by L[k][k] */
    vdivsd  %xmm5, %xmm1, %xmm1
    /* Store L[i][k] */
    vmovsd  %xmm1, (%rbp,%rbx,8)

    /* Next row */
    addq    %r15, %rbp
    decq    %rcx
    jne     column_loop

column_done:
    /* Advance to next column */
    incq    %rbx
    addq    %r15, %r14
    jmp     outer_loop

not_positive_definite:
    /* Return k+1 */
    movq    %rbx, %rax
    incq    %rax
    jmp     restore_and_return

success:
    xorq    %rax, %rax

restore_and_return:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
