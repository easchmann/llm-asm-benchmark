.code64
.globl cholesky
.type cholesky, @function
.section .text
cholesky:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments: rdi = n, rsi = A */
    movq %rdi, %rbx            /* rbx = n (callee-saved) */
    movq %rsi, %r12            /* r12 = A (callee-saved) */
    movq %rbx, %r10
    shlq $3, %r10              /* r10 = n * 8 (row stride in bytes) */
    movq %r12, %r14            /* r14 = row_k_ptr = A */
    xorq %r13, %r13            /* r13 = k = 0 */

outer_loop:
    cmpq %rbx, %r13            /* compare k with n (k - n) */
    jge success                /* if k >= n, done */

    /* sum_sq = sum_{j=0}^{k-1} A[k][j]^2 */
    vxorpd %xmm0, %xmm0, %xmm0     /* xmm0 = 0 (will hold sum_sq) */
    testq %r13, %r13
    jz diag_compute           /* if k == 0, sum_sq = 0 */

    /* Vectorized part for floor(k/4)*4 elements */
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r13, %rax
    andq $-4, %rax            /* rax = k & ~3 */
    xorq %r15, %r15           /* r15 = j */
vec_sum_sq_loop:
    cmpq %rax, %r15           /* compare j with limit (j - limit) */
    jge sum_sq_horizontal     /* if j >= limit, exit vector loop */
    vmovupd (%r14, %r15, 8), %ymm1   /* load 4 elements of row k */
    vmulpd %ymm1, %ymm1, %ymm1       /* square */
    vaddpd %ymm1, %ymm0, %ymm0       /* accumulate */
    addq $4, %r15
    jmp vec_sum_sq_loop

sum_sq_horizontal:
    /* Horizontal add ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      /* xmm0[63:0] = total sum */

    /* Scalar remainder */
    cmpq %r13, %r15           /* compare j with k */
    jge diag_compute          /* if j >= k, done */
scalar_sum_sq_loop:
    movsd (%r14, %r15, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r15
    cmpq %r13, %r15
    jl scalar_sum_sq_loop

diag_compute:
    /* Load diagonal A[k][k] */
    movsd (%r14, %r13, 8), %xmm1
    subsd %xmm0, %xmm1            /* xmm1 = A[k][k] - sum_sq */

    /* Check if positive (and not NaN) */
    vxorpd %xmm2, %xmm2, %xmm2    /* xmm2 = 0.0 */
    ucomisd %xmm2, %xmm1          /* compare xmm1 with 0 */
    ja diag_positive              /* if xmm1 > 0 */

    /* Not positive definite: return k+1 */
    movq %r13, %rax
    incq %rax
    jmp cleanup

diag_positive:
    sqrtsd %xmm1, %xmm1           /* sqrt */
    movsd %xmm1, (%r14, %r13, 8)   /* store L[k][k] */
    vmovapd %xmm1, %xmm13         /* save diagonal for division */

    /* Inner loop: i = k+1 .. n-1 */
    leaq (%r14, %r10), %r15        /* r15 = row_i_ptr = row_{k+1} */
    movq %r13, %r8
    incq %r8                      /* r8 = i = k+1 */
    cmpq %rbx, %r8                /* compare i with n (i - n) */
    jge next_k                    /* no inner loop if i >= n */

inner_loop:
    /* dot = sum_{j=0}^{k-1} A[i][j] * A[k][j] */
    vxorpd %xmm0, %xmm0, %xmm0     /* xmm0 = 0 */
    testq %r13, %r13
    jz dot_done                   /* if k == 0, dot = 0 */

    vxorpd %ymm0, %ymm0, %ymm0
    movq %r13, %rax
    andq $-4, %rax
    xorq %r9, %r9                 /* r9 = j */
vec_dot_loop:
    cmpq %rax, %r9                /* compare j with limit */
    jge dot_horizontal            /* if j >= limit, exit vector loop */
    vmovupd (%r14, %r9, 8), %ymm1   /* row_k[j..j+3] */
    vmovupd (%r15, %r9, 8), %ymm2   /* row_i[j..j+3] */
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r9
    jmp vec_dot_loop

dot_horizontal:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmpq %r13, %r9                /* compare j with k */
    jge dot_done                  /* if j >= k, done */
scalar_dot_loop:
    movsd (%r14, %r9, 8), %xmm1
    mulsd (%r15, %r9, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %r9
    cmpq %r13, %r9
    jl scalar_dot_loop

dot_done:
    /* Update A[i][k] = (A[i][k] - dot) / L[k][k] */
    movsd (%r15, %r13, 8), %xmm1   /* load A[i][k] */
    subsd %xmm0, %xmm1            /* subtract dot */
    divsd %xmm13, %xmm1           /* divide by diagonal */
    movsd %xmm1, (%r15, %r13, 8)   /* store L[i][k] */

    /* Next i */
    addq %r10, %r15               /* row_i_ptr += stride */
    incq %r8
    cmpq %rbx, %r8                /* compare i with n */
    jl inner_loop                 /* loop while i < n */

next_k:
    addq %r10, %r14               /* row_k_ptr += stride */
    incq %r13
    jmp outer_loop

success:
    xorq %rax, %rax               /* return 0 */

cleanup:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size cholesky, .-cholesky
