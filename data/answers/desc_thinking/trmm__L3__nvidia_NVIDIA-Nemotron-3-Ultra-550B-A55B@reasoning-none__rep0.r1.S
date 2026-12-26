/* 
 * x86-64 implementation of trmm: B = alpha * A^T * B
 * A is m x m unit lower triangular, B is m x n (row-major)
 * Uses AVX2 for vectorized processing
 */

.text
.align 16
.globl trmm
.type trmm, @function
trmm:
    /* 
     * System V AMD64 calling convention:
     * rdi = m, rsi = n, xmm0 = alpha
     * rdx = A, rcx = B
     * Return: void (B modified in-place)
     */
    
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r10           /* m */
    movq %rsi, %r11           /* n */
    movq %rdx, %r12           /* A */
    movq %rcx, %r13           /* B */
    vmovsd %xmm0, %xmm15      /* alpha */
    
    /* Check if n == 0 or m == 0 (but problem says m,n >= 1) */
    testq %r11, %r11
    je .Lreturn
    testq %r10, %r10
    je .Lreturn
    
    /* Precompute m*8 for stride calculations */
    leaq (%r10,%r10,4), %r14      /* %r14 = m*5 */
    leaq (%r14,%r10,2), %r14      /* %r14 = m*7 */
    leaq (%r14,%r10), %r14        /* %r14 = m*8 (bytes per row) */
    /* Actually simpler: */
    movq %r10, %r14
    shlq $3, %r14                 /* %r14 = m * 8 (row stride in bytes) */
    
    /* Main loop over columns of B (j = 0 to n-1) */
    xorq %r15, %r15           /* j = 0 */
.Lcol_loop:
    /* For each column j, compute output rows i = 0 to m-1 */
    /* C[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j] */
    /* A is unit lower triangular: A[k][i] = 1 if k==i, else from memory if k>i, else 0 */
    
    /* Process output rows in chunks of 4 */
    xorq %rax, %rax           /* i = 0 */
.Lrow_chunk_loop:
    cmpq %r10, %rax
    jge .Lcol_done
    
    /* Check how many rows remain */
    movq %r10, %rbx
    subq %rax, %rbx           /* remaining rows = m - i */
    cmpq $4, %rbx
    jl .Lrow_scalar_loop
    
    /* Vectorized path: 4 rows at a time (i, i+1, i+2, i+3) */
    /* Initialize 4 accumulators */
    vxorpd %ymm0, %ymm0, %ymm0    /* acc for row i */
    vxorpd %ymm1, %ymm1, %ymm1    /* acc for row i+1 */
    vxorpd %ymm2, %ymm2, %ymm2    /* acc for row i+2 */
    vxorpd %ymm3, %ymm3, %ymm3    /* acc for row i+3 */
    
    /* k loops from m-1 down to i+3 (all 4 rows active) */
    movq %r10, %rbx
    decq %rbx                 /* k = m-1 */
    leaq 3(%rax), %rcx        /* i+3 */
    
.Lk_loop_all4:
    cmpq %rcx, %rbx
    jl .Lk_loop_partial
    
    /* Load A[k][i..i+3] - 4 contiguous doubles */
    leaq (%r12, %rbx, 8), %rdx       /* &A[k][0] */
    addq %rax, %rdx                  /* &A[k][i] */
    vmovupd (%rdx), %ymm4            /* A[k][i..i+3] */
    
    /* Load B[k][j] and broadcast */
    leaq (%r13, %rbx, 8), %rdx       /* &B[k][0] */
    addq %r15, %rdx                  /* &B[k][j] */
    vmovsd (%rdx), %xmm5
    vbroadcastsd %xmm5, %ymm5
    
    /* Multiply and accumulate */
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0       /* all 4 accumulators updated */
    
    decq %rbx
    jmp .Lk_loop_all4
    
.Lk_loop_partial:
    /* Handle k = i+2, i+1, i for respective rows */
    /* Row i+3: k from i+2 down to i+3 (only k=i+2 if i+3 < m) */
    /* Actually: row i+3 needs k from i+3 to m-1, already done down to i+3 */
    /* Now k = i+2: contributes to rows i, i+1, i+2 */
    /* k = i+1: contributes to rows i, i+1 */
    /* k = i: contributes to row i (diagonal = 1) */
    
    /* k = i+2 */
    cmpq %rax, %rbx
    jl .Lk_done_partial
    leaq 2(%rax), %rcx
    cmpq %rcx, %rbx
    jne .Lskip_k_i2
    
    leaq (%r12, %rbx, 8), %rdx
    addq %rax, %rdx
    vmovupd (%rdx), %ymm4            /* A[k][i..i+3] */
    
    leaq (%r13, %rbx, 8), %rdx
    addq %r15, %rdx
    vmovsd (%rdx), %xmm5
    vbroadcastsd %xmm5, %ymm5
    
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm4, %ymm2, %ymm2
    
.Lskip_k_i2:
    /* k = i+1 */
    leaq 1(%rax), %rcx
    cmpq %rcx, %rbx
    jne .Lskip_k_i1
    
    leaq (%r12, %rbx, 8), %rdx
    addq %rax, %rdx
    vmovupd (%rdx), %ymm4
    
    leaq (%r13, %rbx, 8), %rdx
    addq %r15, %rdx
    vmovsd (%rdx), %xmm5
    vbroadcastsd %xmm5, %ymm5
    
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm4, %ymm1, %ymm1
    
.Lskip_k_i1:
    /* k = i (diagonal) */
    cmpq %rax, %rbx
    jne .Lk_done_partial
    
    /* Diagonal: A[i][i] = 1, so add B[i][j] to row i accumulator */
    leaq (%r13, %rbx, 8), %rdx
    addq %r15, %rdx
    vmovsd (%rdx), %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    
.Lk_done_partial:
    /* Multiply accumulators by alpha */
    vbroadcastsd %xmm15, %ymm5
    vmulpd %ymm5, %ymm0, %ymm0
    vmulpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm5, %ymm2, %ymm2
    vmulpd %ymm5, %ymm3, %ymm3
    
    /* Store results to B[i..i+3][j] */
    leaq (%r13, %rax, 8), %rdx       /* &B[i][0] */
    addq %r15, %rdx                  /* &B[i][j] */
    
    vmovsd %xmm0, (%rdx)             /* B[i][j] */
    vmovsd %xmm1, %r14(%rdx)         /* B[i+1][j] at +m*8 */
    addq %r14, %rdx
    vmovsd %xmm2, (%rdx)             /* B[i+2][j] */
    addq %r14, %rdx
    vmovsd %xmm3, (%rdx)             /* B[i+3][j] */
    
    addq $4, %rax
    jmp .Lrow_chunk_loop
    
.Lrow_scalar_loop:
    /* Scalar loop for remaining 1-3 rows */
    movq %rax, %rbx
.Lscalar_row:
    cmpq %r10, %rbx
    jge .Lcol_done
    
    /* Compute row %rbx */
    vxorpd %xmm0, %xmm0, %xmm0
    
    /* k from m-1 down to %rbx+1 */
    movq %r10, %rcx
    decq %rcx                       /* k = m-1 */
.Lscalar_k_loop:
    cmpq %rbx, %rcx
    jle .Lscalar_diagonal
    
    /* Load A[k][%rbx] */
    leaq (%r12, %rcx, 8), %rdx
    addq %rbx, %rdx
    vmovsd (%rdx), %xmm1
    
    /* Load B[k][j] */
    leaq (%r13, %rcx, 8), %rdx
    addq %r15, %rdx
    vmovsd (%rdx), %xmm2
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    decq %rcx
    jmp .Lscalar_k_loop
    
.Lscalar_diagonal:
    /* Diagonal: add B[%rbx][j] * 1 */
    leaq (%r13, %rbx, 8), %rdx
    addq %r15, %rdx
    vmovsd (%rdx), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    /* Multiply by alpha and store */
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    
    incq %rbx
    jmp .Lscalar_row
    
.Lcol_done:
    incq %r15
    cmpq %r11, %r15
    jl .Lcol_loop
    
.Lreturn:
    /* Restore registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmm, .-trmm
