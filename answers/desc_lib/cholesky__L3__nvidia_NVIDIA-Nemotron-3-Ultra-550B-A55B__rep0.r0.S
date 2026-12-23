/* Cholesky factorization in x86-64 assembly (AVX/SSE2)
 * long cholesky(long n, double *A)
 * A is n x n row-major, lower triangle overwritten with L.
 * Returns 0 on success, k+1 if leading (k+1)x(k+1) block not positive definite.
 */
 
 .globl cholesky
 .type cholesky, @function
 .section .text
cholesky:
    /* Save callee-saved registers */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    /* Arguments: rdi = n, rsi = A */
    mov rbx, rdi            /* rbx = n (callee-saved) */
    mov r12, rsi            /* r12 = A (callee-saved) */
    mov r10, rbx
    shl r10, 3              /* r10 = n * 8 (row stride in bytes) */
    mov r14, r12            /* r14 = row_k_ptr = A */
    xor r13, r13            /* r13 = k = 0 */

outer_loop:
    cmp r13, rbx
    jge success             /* if k >= n, done */

    /* sum_sq = sum_{j=0}^{k-1} A[k][j]^2 */
    vxorpd xmm0, xmm0, xmm0     /* xmm0 = 0 (will hold sum_sq) */
    test r13, r13
    jz diag_compute        /* if k == 0, sum_sq = 0 */

    /* Vectorized part for floor(k/4)*4 elements */
    vxorpd ymm0, ymm0, ymm0
    mov rax, r13
    and rax, -4            /* rax = k & ~3 */
    xor r15, r15           /* r15 = j */
vec_sum_sq_loop:
    cmp r15, rax
    jge sum_sq_horizontal
    vmovupd ymm1, [r14 + r15*8]   /* load 4 elements of row k */
    vmulpd ymm1, ymm1, ymm1       /* square */
    vaddpd ymm0, ymm0, ymm1       /* accumulate */
    add r15, 4
    jmp vec_sum_sq_loop

sum_sq_horizontal:
    /* Horizontal add ymm0 -> xmm0 */
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0      /* xmm0[63:0] = total sum */

    /* Scalar remainder */
    cmp r15, r13
    jge diag_compute
scalar_sum_sq_loop:
    movsd xmm1, [r14 + r15*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm0, xmm1
    inc r15
    cmp r15, r13
    jl scalar_sum_sq_loop

diag_compute:
    /* Load diagonal A[k][k] */
    movsd xmm1, [r14 + r13*8]
    subsd xmm1, xmm0            /* xmm1 = A[k][k] - sum_sq */

    /* Check if positive (and not NaN) */
    xorpd xmm2, xmm2            /* xmm2 = 0.0 */
    ucomisd xmm1, xmm2
    ja diag_positive            /* CF=0, ZF=0, PF=0 -> >0 */

    /* Not positive definite: return k+1 */
    mov rax, r13
    inc rax
    jmp cleanup

diag_positive:
    sqrtsd xmm1, xmm1           /* sqrt */
    movsd [r14 + r13*8], xmm1   /* store L[k][k] */
    movapd xmm13, xmm1          /* save diagonal for division */

    /* Inner loop: i = k+1 .. n-1 */
    lea r15, [r14 + r10]        /* r15 = row_i_ptr = row_{k+1} */
    mov r8, r13
    inc r8                      /* r8 = i = k+1 */
    cmp r8, rbx
    jge next_k                  /* no inner loop if k+1 >= n */

inner_loop:
    /* dot = sum_{j=0}^{k-1} A[i][j] * A[k][j] */
    vxorpd xmm0, xmm0, xmm0     /* xmm0 = 0 */
    test r13, r13
    jz dot_done                 /* if k == 0, dot = 0 */

    vxorpd ymm0, ymm0, ymm0
    mov rax, r13
    and rax, -4
    xor r9, r9                  /* r9 = j */
vec_dot_loop:
    cmp r9, rax
    jge dot_horizontal
    vmovupd ymm1, [r14 + r9*8]   /* row_k[j..j+3] */
    vmovupd ymm2, [r15 + r9*8]   /* row_i[j..j+3] */
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    add r9, 4
    jmp vec_dot_loop

dot_horizontal:
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    cmp r9, r13
    jge dot_done
scalar_dot_loop:
    movsd xmm1, [r14 + r9*8]
    mulsd xmm1, [r15 + r9*8]
    addsd xmm0, xmm0, xmm1
    inc r9
    cmp r9, r13
    jl scalar_dot_loop

dot_done:
    /* Update A[i][k] = (A[i][k] - dot) / L[k][k] */
    movsd xmm1, [r15 + r13*8]   /* load A[i][k] */
    subsd xmm1, xmm0            /* subtract dot */
    divsd xmm1, xmm13           /* divide by diagonal */
    movsd [r15 + r13*8], xmm1   /* store L[i][k] */

    /* Next i */
    add r15, r10                /* row_i_ptr += stride */
    inc r8
    cmp r8, rbx
    jl inner_loop

next_k:
    add r14, r10                /* row_k_ptr += stride */
    inc r13
    jmp outer_loop

success:
    xor rax, rax                /* return 0 */

cleanup:
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

 .size cholesky, .-cholesky
