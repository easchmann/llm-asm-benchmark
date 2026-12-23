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

    /* Compute row stride = n * 8 (bytes per row) */
    movq    %r12, %r15
    shlq    $3, %r15              /* r15 = n * 8 */

outer_loop:
    cmpq    %rbx, %r12
    jge     success               /* if k >= n, done */

    /* ----------------------------------------------------------------
     * Compute diagonal element L[k][k] = sqrt(A[k][k] - sum_{j<k} L[k][j]^2)
     * ---------------------------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0   /* sum = 0 */
    xorq    %rdx, %rdx            /* j = 0 */
    cmpq    %rbx, %rdx
    je      diag_load             /* if k == 0, skip sum loop */

diag_sum_loop:
    vmovsd  (%r14,%rdx,8), %xmm1  /* load L[k][j] */
    vmulsd  %xmm1, %xmm1, %xmm1   /* square */
    vaddsd  %xmm1, %xmm0, %xmm0   /* accumulate */
    incq    %rdx
    cmpq    %rdx, %rbx
    jl      diag_sum_loop

diag_load:
    /* Load A[k][k] */
    vmovsd  (%r14,%rbx,8), %xmm1
    /* Subtract sum of squares */
    vsubsd  %xmm0, %xmm1, %xmm1
    /* Check positive definiteness: diag <= 0 ? */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    jbe     not_positive_definite

    /* Compute sqrt and store back to diagonal */
    vsqrtsd %xmm1, %xmm1, %xmm2   /* xmm2 = L[k][k] */
    vmovsd  %xmm2, (%r14,%rbx,8)
    vmovapd %xmm2, %xmm3          /* save L[k][k] in xmm3 for division */

    /* ----------------------------------------------------------------
     * Update column k for rows i = k+1 .. n-1
     * L[i][k] = (A[i][k] - sum_{j<k} L[i][j]*L[k][j]) / L[k][k]
     * ---------------------------------------------------------------- */
    /* row_i_ptr = row_k_ptr + stride (first row below diagonal) */
    leaq    (%r14,%r15), %rbp
    /* Number of rows to process: n - k - 1 */
    movq    %r12, %rcx
    subq    %rbx, %rcx
    decq    %rcx
    jle     column_done

column_loop:
    /* Dot product of row_i[0..k-1] and row_k[0..k-1] */
    vxorpd  %xmm0, %xmm0, %xmm0   /* sum = 0 */
    xorq    %rdx, %rdx            /* j = 0 */
    cmpq    %rbx, %rdx
    je      col_load              /* if k == 0, skip sum loop */

col_sum_loop:
    vmovsd  (%rbp,%rdx,8), %xmm1  /* L[i][j] */
    vmovsd  (%r14,%rdx,8), %xmm4  /* L[k][j] */
    vmulsd  %xmm1, %xmm4, %xmm1   /* multiply */
    vaddsd  %xmm1, %xmm0, %xmm0   /* accumulate */
    incq    %rdx
    cmpq    %rdx, %rbx
    jl      col_sum_loop

col_load:
    /* Load A[i][k] */
    vmovsd  (%rbp,%rbx,8), %xmm1
    /* Subtract dot product */
    vsubsd  %xmm0, %xmm1, %xmm1
    /* Divide by L[k][k] */
    vdivsd  %xmm3, %xmm1, %xmm1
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
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
