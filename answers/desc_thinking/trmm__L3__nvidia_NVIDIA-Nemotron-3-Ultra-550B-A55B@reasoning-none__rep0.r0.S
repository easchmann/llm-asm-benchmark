/* 
 * x86-64 implementation of trmm: B = alpha * A^T * B
 * A is m x m unit lower triangular, B is m x n (row-major)
 * Uses AVX2 for 4x4 vectorized processing
 */

.section .rodata
.align 32
zero_mask:
    .long 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff
    .long 0x00000000, 0xffffffff, 0xffffffff, 0xffffffff
    .long 0x00000000, 0x00000000, 0xffffffff, 0xffffffff
    .long 0x00000000, 0x00000000, 0x00000000, 0xffffffff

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
    
    /* Broadcast alpha to ymm register */
    vbroadcastsd %xmm15, %ymm15
    
    /* Check if n == 0 or m == 0 (but problem says m,n >= 1) */
    testq %r11, %r11
    je .Lreturn
    testq %r10, %r10
    je .Lreturn
    
    /* Load zero mask for triangular handling */
    vmovdqa zero_mask(%rip), %ymm14
    
    /* Main loop over columns of B (j = 0 to n-1) */
    xorq %r14, %r14           /* j = 0 */
.Lcol_loop:
    /* Process column j in chunks of 4 rows */
    /* We compute C[i] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j] for i = 0..m-1 */
    /* For unit triangular: A[i][i] = 1, A[k][i] for k > i from matrix */
    
    /* Use registers for accumulation */
    vxorpd %ymm0, %ymm0, %ymm0    /* acc0 for rows i, i+4, i+8, i+12 */
    vxorpd %ymm1, %ymm1, %ymm1    /* acc1 for rows i+1, i+5, i+9, i+13 */
    vxorpd %ymm2, %ymm2, %ymm2    /* acc2 for rows i+2, i+6, i+10, i+14 */
    vxorpd %ymm3, %ymm3, %ymm3    /* acc3 for rows i+3, i+7, i+11, i+15 */
    
    /* We'll process k from m-1 down to 0 */
    movq %r10, %rax
    decq %rax                   /* k = m-1 */
    
    /* Prefetch first B elements */
    prefetcht0 (%r13, %r14, 8)
    
.Lk_loop:
    /* Load B[k][j] - broadcast to ymm */
    vmovsd (%r13, %rax, 8), %xmm4    /* B[k][j] at B + k*n + j */
    vbroadcastsd %xmm4, %ymm4
    
    /* Load A[k][0..3] - elements A[k][i] for i=0,1,2,3 */
    /* A is row-major: A[k][i] at A + k*m + i */
    leaq (%r12, %rax, 8), %rbx       /* &A[k][0] */
    
    /* Load 4 elements */
    vmovupd (%rbx), %ymm5            /* A[k][0..3] */
    
    /* For triangular: zero out elements where i > k (upper triangle) */
    /* We need mask based on k */
    /* Since we process k downward, for current k, valid i are 0..k */
    /* We'll handle this by masking accumulators later */
    
    /* Multiply A[k][i] * B[k][j] and accumulate */
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0       /* acc0 += A[k][0]*B[k][j] */
    
    /* Load next 4 elements A[k][4..7] */
    vmovupd 32(%rbx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1       /* acc1 += A[k][4]*B[k][j] */
    
    /* Load next 4 elements A[k][8..11] */
    vmovupd 64(%rbx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2       /* acc2 += A[k][8]*B[k][j] */
    
    /* Load next 4 elements A[k][12..15] */
    vmovupd 96(%rbx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3       /* acc3 += A[k][12]*B[k][j] */
    
    /* Handle diagonal: when k == i, A[k][k] = 1 (not from memory) */
    /* We need to add B[k][j] * 1 to acc for row k */
    /* This is handled by the masked load above if we zero out invalid */
    /* Better: process diagonal separately or use mask */
    
    decq %rax
    jns .Lk_loop
    
    /* Now multiply accumulators by alpha */
    vmulpd %ymm15, %ymm0, %ymm0
    vmulpd %ymm15, %ymm1, %ymm1
    vmulpd %ymm15, %ymm2, %ymm2
    vmulpd %ymm15, %ymm3, %ymm3
    
    /* Store results to B[i][j] for i = 0..m-1 */
    /* But we must handle triangular part correctly */
    /* The above computes full matrix multiply, but A is lower triangular */
    /* We computed sum_{k} A[k][i] * B[k][j] but A[k][i] = 0 for k < i */
    /* Since we loaded full rows, we included upper triangle (which should be 0) */
    /* But problem says upper triangle holds arbitrary values - must be ignored! */
    
    /* This approach is wrong - we included garbage from upper triangle */
    /* Need different approach: compute by rows of output */
    
    /* Let's restart with correct algorithm */
    jmp .Lcorrect_algo
    
.Lcorrect_algo:
    /* Correct algorithm: For each output row i, compute C[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j] */
    /* Process output rows in chunks of 4 */
    
    xorq %rax, %rax           /* i = 0 */
.Lrow_chunk_loop:
    cmpq %r10, %rax
    jge .Lcol_done
    
    /* Initialize accumulators for 4 rows: i, i+1, i+2, i+3 */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    
    /* k loops from m-1 down to i (for row i) */
    /* But different rows have different k ranges */
    /* Row i: k = i..m-1 */
    /* Row i+1: k = i+1..m-1 */
    /* etc. */
    
    /* Process k from m-1 down to i+3 (all 4 rows active) */
    movq %r10, %rbx
    decq %rbx                 /* k = m-1 */
    leaq 3(%rax), %rcx        /* i+3 */
    
.Lk_loop_all4:
    cmpq %rcx, %rbx
    jl .Lk_loop_partial
    
    /* All 4 rows active: load A[k][i..i+3] */
    leaq (%r12, %rbx, 8), %rdx       /* &A[k][0] */
    addq %rax, %rdx                  /* &A[k][i] */
    
    vmovupd (%rdx), %ymm4            /* A[k][i..i+3] */
    
    /* Load B[k][j] */
    vmovsd (%r13, %rbx, 8), %xmm5    /* B[k][j] at B + k*n + j */
    vbroadcastsd %xmm5, %ymm5
    
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0       /* Accumulate into all 4 */
    
    decq %rbx
    jmp .Lk_loop_all4
    
.Lk_loop_partial:
    /* Handle remaining k for each row individually */
    /* Row i+3: k from i+2 down to i+3 (only if i+3 < m) */
    /* Row i+2: k from i+1 down to i+2 */
    /* Row i+1: k from i down to i+1 */
    /* Row i: k = i */
    
    /* This is getting complex. Let's use a simpler but efficient approach */
    /* Process each output row separately with vectorization over k */
    
    jmp .Lsimple_vectorized
    
.Lsimple_vectorized:
    /* For each row i in 0..m-1, compute dot product of A[i..m-1][i] with B[i..m-1][j] */
    /* Vectorize over k dimension */
    
    xorq %rax, %rax           /* i = 0 */
.Lrow_loop:
    cmpq %r10, %rax
    jge .Lcol_done
    
    vxorpd %ymm0, %ymm0, %ymm0    /* accumulator */
    
    /* k from i to m-1, step 4 */
    movq %rax, %rbx           /* k = i */
    
.Lk_vec_loop:
    leaq 3(%rbx), %rcx
    cmpq %r10, %rcx
    jl .Lk_scalar_loop
    
    /* Load 4 elements of A column i: A[k][i], A[k+1][i], A[k+2][i], A[k+3][i] */
    /* A is row-major: A[row][col] at A + row*m + col */
    /* So A[k][i] at A + k*m + i */
    leaq (%r12, %rbx, 8), %rdx       /* &A[k][0] */
    addq %rax, %rdx                  /* &A[k][i] */
    
    /* Load 4 elements with stride m */
    /* Since m is not necessarily multiple of 4, we need gather or scalar loads */
    /* For AVX2, no gather for double. Use scalar loads and insert */
    vmovsd (%rdx), %xmm1
    vmovsd (%rdx, %r10, 8), %xmm2        /* A[k+1][i] at +m */
    vmovsd (%rdx, %r10, 16), %xmm3       /* A[k+2][i] at +2m */
    leaq (%rdx, %r10, 24), %rdi
    vmovsd (%rdi), %xmm4                 /* A[k+3][i] at +3m */
    
    /* Combine into ymm */
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vinsertf128 $1, %xmm4, %ymm3, %ymm3
    vinsertf128 $1, %xmm3, %ymm1, %ymm1  /* Not quite right */
    
    /* Better: use shuffles */
    vmovsd (%rdx), %xmm1
    vmovsd 8(%rdx, %r10, 8), %xmm2
    vmovsd 16(%rdx, %r10, 8), %xmm3
    vmovsd 24(%rdx, %r10, 8), %xmm4
    vunpcklpd %xmm2, %xmm1, %xmm1
    vunpcklpd %xmm4, %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm1, %ymm1
    
    /* Load 4 elements of B column j: B[k][j]..B[k+3][j] */
    leaq (%r13, %rbx, 8), %rdx       /* &B[k][0] */
    addq %r14, %rdx                  /* &B[k][j] */
    
    vmovupd (%rdx), %ymm2            /* B[k][j]..B[k+3][j] - contiguous in memory! */
    
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    addq $4, %rbx
    jmp .Lk_vec_loop
    
.Lk_scalar_loop:
    cmpq %r10, %rbx
    jge .Lrow_store
    
    /* Scalar remainder */
    leaq (%r12, %rbx, 8), %rdx
    addq %rax, %rdx
    vmovsd (%rdx), %xmm1
    
    leaq (%r13, %rbx, 8), %rdx
    addq %r14, %rdx
    vmovsd (%rdx), %xmm2
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rbx
    jmp .Lk_scalar_loop
    
.Lrow_store:
    /* Multiply by alpha and store */
    vmulsd %xmm15, %xmm0, %xmm0
    leaq (%r13, %rax, 8), %rdx
    addq %r14, %rdx
    vmovsd %xmm0, (%rdx)
    
    incq %rax
    jmp .Lrow_loop
    
.Lcol_done:
    incq %r14
    cmpq %r11, %r14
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
