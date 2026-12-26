.globl mvt
.type mvt, @function
mvt:
    /* 
     * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
     * Registers (System V AMD64 ABI):
     *   rdi = n
     *   rsi = x1
     *   rdx = x2
     *   rcx = y_1
     *   r8  = y_2
     *   r9  = A
     * 
     * Computes:
     *   x1 = x1 + A * y_1
     *   x2 = x2 + A^T * y_2
     */
    
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r11     /* %r11 = n */
    movq %rsi, %r12     /* %r12 = x1 */
    movq %rdx, %r13     /* %r13 = x2 */
    movq %rcx, %r14     /* %r14 = y_1 */
    movq %r8, %r15      /* %r15 = y_2 */
    /* %r9 = A (kept in r9) */

    testq %r11, %r11
    jle .L_done

    xorq %rax, %rax     /* %rax = i (row index) */

.L_outer_loop:
    /* --- Process row i --- */
    /* Load x1[i] and x2[i] */
    vmovsd (%r12,%rax,8), %xmm0      /* xmm0 = x1[i] */
    vmovsd (%r13,%rax,8), %xmm1      /* xmm1 = x2[i] */

    /* Initialize accumulators for dot products */
    vxorpd %xmm2, %xmm2, %xmm2       /* xmm2 = sum1 (A[i][:] * y_1[:]) */
    vxorpd %xmm3, %xmm3, %xmm3       /* xmm3 = sum2 (A[:][i] * y_2[:]) */

    xorq %rbx, %rbx     /* %rbx = j (column index) */

.L_inner_loop:
    /* Check if we can process 4 elements (j+3 < n) */
    leaq 3(%rbx), %rdx
    cmpq %r11, %rdx
    jae .L_inner_tail

    /* --- Process 4 elements (j, j+1, j+2, j+3) --- */
    /* Addresses for A[i][j], A[i][j+1], ... */
    leaq (%r9,%rax,8), %rdx
    imulq %r11, %rdx
    leaq (%rdx,%rbx,8), %rdx        /* %rdx = &A[i*n + j] */
    
    /* Load 4 elements from row i of A (A[i][j..j+3]) */
    vmovupd (%rdx), %ymm6           /* ymm6 = A[i][j..j+3] */
    /* Load 4 elements from y_1 */
    vmovupd (%r14,%rbx,8), %ymm7    /* ymm7 = y_1[j..j+3] */
    
    /* Multiply A_row * y_1 */
    vmulpd %ymm7, %ymm6, %ymm6
    /* Horizontal add for sum1 */
    vhaddpd %ymm6, %ymm6, %ymm6
    vperm2f128 $0x1, %ymm6, %ymm6, %ymm8  /* swap halves */
    vaddpd %ymm8, %ymm6, %ymm6
    vextractf128 $0x1, %ymm6, %xmm8      /* extract high 128 bits */
    vaddsd %xmm8, %xmm6, %xmm6           /* add high 64 bits to low 64 bits */
    vaddsd %xmm6, %xmm2, %xmm2           /* Accumulate to sum1 (xmm2) */

    /* --- Column access for x2 (A^T * y_2) --- */
    /* Need A[j][i], A[j+1][i], A[j+2][i], A[j+3][i] */
    /* Addresses: A + (j+k)*n*8 + i*8 */
    /* Scalar loads for column, unrolled. */
    
    /* Element j */
    movq %rbx, %rdx
    imulq %r11, %rdx
    addq %rax, %rdx                 /* rdx = j*n + i */
    vmovsd (%r9,%rdx,8), %xmm6      /* A[j][i] */
    vmovsd (%r15,%rbx,8), %xmm7     /* y_2[j] */
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3

    /* Element j+1 */
    movq %rbx, %rdx
    incq %rdx
    imulq %r11, %rdx
    addq %rax, %rdx
    vmovsd (%r9,%rdx,8), %xmm6
    vmovsd (%r15,%rbx,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3

    /* Element j+2 */
    movq %rbx, %rdx
    addq $2, %rdx
    imulq %r11, %rdx
    addq %rax, %rdx
    vmovsd (%r9,%rdx,8), %xmm6
    vmovsd (%r15,%rbx,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3

    /* Element j+3 */
    movq %rbx, %rdx
    addq $3, %rdx
    imulq %r11, %rdx
    addq %rax, %rdx
    vmovsd (%r9,%rdx,8), %xmm6
    vmovsd (%r15,%rbx,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3

    addq $4, %rbx
    jmp .L_inner_loop

.L_inner_tail:
    /* Process remaining elements (1, 2, or 3) */
    cmpq %r11, %rbx
    jge .L_inner_done

    /* Element 1 */
    movq %rbx, %rdx
    imulq %r11, %rdx
    addq %rax, %rdx
    vmovsd (%r9,%rdx,8), %xmm6      /* A[i][j] for row, A[j][i] for col */
    vmovsd (%r14,%rbx,8), %xmm7     /* y_1[j] */
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2
    vmovsd (%r15,%rbx,8), %xmm7     /* y_2[j] */
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3
    incq %rbx
    cmpq %r11, %rbx
    jge .L_inner_done

    /* Element 2 */
    movq %rbx, %rdx
    imulq %r11, %rdx
    addq %rax, %rdx
    vmovsd (%r9,%rdx,8), %xmm6
    vmovsd (%r14,%rbx,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2
    vmovsd (%r15,%rbx,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3
    incq %rbx
    cmpq %r11, %rbx
    jge .L_inner_done

    /* Element 3 */
    movq %rbx, %rdx
    imulq %r11, %rdx
    addq %rax, %rdx
    vmovsd (%r9,%rdx,8), %xmm6
    vmovsd (%r14,%rbx,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2
    vmovsd (%r15,%rbx,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3
    incq %rbx

.L_inner_done:
    /* Add to x1[i], x2[i] */
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd %xmm0, (%r12,%rax,8)
    vmovsd %xmm1, (%r13,%rax,8)

    incq %rax
    cmpq %r11, %rax
    jl .L_outer_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
