/*
 * atax: y = A^T (A x)
 * 
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * System V ABI:
 *   rdi = m
 *   rsi = n
 *   rdx = A
 *   rcx = x
 *   r8  = y
 *   r9  = tmp
 */

    .globl atax
    .type atax, @function

atax:
    /*
     * Register plan:
     * rdi = m (row counter, decremented)
     * rsi = n (kept constant)
     * rdx = A pointer (advances by 8*n per row)
     * rcx = x (kept constant)
     * r8  = y (kept constant)
     * r9  = tmp pointer (advances by 8 per row)
     * r10 = column index j
     * r11 = n & -4 (end of vector part for columns)
     */
    
    /* Compute n & -4 */
    movq %rsi, %r11
    andq $-4, %r11
    
    /* Clear y (n doubles) */
    
    /* Vector part of clearing y: 4 doubles at a time */
    movq $0, %r10
    testq %r11, %r11
    jz .clear_y_scalar
    
.clear_y_vec:
    vpxor %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %r10, 8)
    
    addq $4, %r10
    cmpq %r11, %r10
    jb .clear_y_vec
    
.clear_y_scalar:
    /* Scalar part of clearing y */
    testq %r10, %r10
    jne .clear_y_scalar_loop
    
    /* If r10 == 0, we need to clear all n elements */
    movq $0, %r10
    
.clear_y_scalar_loop:
    cmpq %rsi, %r10
    jge .step2_start
    
    vpxor %xmm0, %xmm0
    vmovsd %xmm0, (%r8, %r10, 8)
    incq %r10
    jmp .clear_y_scalar_loop
    
.step2_start:
    /* Step 2: For each row i (0 to m-1):
     *   a. Compute dot product s = sum_j A[i][j] * x[j]
     *   b. Store s to tmp[i]
     *   c. Update y[j] += A[i][j] * s for all j
     */
    
    /* rdx = A + 8*n*i, r9 = tmp + 8*i */
    /* rdi = m (remaining rows) */
    
    testq %rdi, %rdi
    jz .done
    
.row_loop:
    /* Compute dot product of A[i,:] and x */
    
    /* Vector part: process 4 columns at a time */
    vpxor %ymm0, %ymm0
    
    /* r10 = column index within current row */
    movq $0, %r10
    testq %r11, %r11
    jz .scalar_dot
    
.vec_dot:
    /* Load 4 doubles from A[i][j..j+3] and x[j..j+3] */
    /* A[i][j] = rdx + j*8 */
    /* x[j] = rcx + j*8 */
    
    vmovupd (%rdx, %r10, 8), %ymm1
    vmovupd (%rcx, %r10, 8), %ymm2
    vmulpd %ymm2, %ymm1
    vaddpd %ymm1, %ymm0
    
    addq $4, %r10
    cmpq %r11, %r10
    jb .vec_dot
    
    /* Sum the 4 lanes of ymm0 into one scalar */
    /* ymm0 = [s0, s1, s2, s3] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0
    /* xmm0 = [s0+s2, s1+s3] */
    
    /* Add the two elements of xmm0 */
    vmovshdup %xmm0, %xmm1   /* xmm1 = [s1+s3, s1+s3] */
    vaddsd %xmm1, %xmm0     /* xmm0 low = (s0+s2) + (s1+s3) = sum */
    
    /* Now handle scalar part for remaining columns (n - r11) */
    testq %r10, %r10
    jne .scalar_dot_done
    
    /* If r11 == 0, r10 == 0, so we process all n columns in scalar */
    
.scalar_dot:
    /* Add remaining scalar elements */
    /* r10 points to the next column to process */
    cmpq %rsi, %r10
    jge .scalar_dot_done
    
.scalar_dot_loop:
    vmovsd (%rdx, %r10, 8), %xmm1
    vmovsd (%rcx, %r10, 8), %xmm2
    vmulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0
    
    incq %r10
    cmpq %rsi, %r10
    jb .scalar_dot_loop
    
.scalar_dot_done:
    /* The dot product is in xmm0 low double */
    
    /* Store to tmp[i] at r9 */
    vmovsd %xmm0, (%r9)
    
    /* Step 3: Update y[j] += A[i][j] * s for all j */
    /* s is stored in tmp[i] at r9, and also in xmm0 low double */
    
    /* Vector part: process 4 columns at a time */
    movq $0, %r10
    testq %r11, %r11
    jz .update_y_scalar
    
.update_y_vec:
    /* Load A[i][j..j+3] */
    vmovupd (%rdx, %r10, 8), %ymm1
    
    /* Load s (the dot product) - broadcast it to all 4 lanes */
    /* s is in tmp[i] at r9 */
    vmovsd (%r9), %xmm2       /* xmm2 low = s */
    vpbroadcastq %xmm2, %ymm2 /* ymm2 = [s, s, s, s] */
    
    /* Multiply A[i][j..j+3] by s */
    vmulpd %ymm2, %ymm1
    
    /* Load current y[j..j+3] */
    vmovupd (%r8, %r10, 8), %ymm3
    
    /* Add and store */
    vaddpd %ymm1, %ymm3
    vmovupd %ymm3, (%r8, %r10, 8)
    
    addq $4, %r10
    cmpq %r11, %r10
    jb .update_y_vec
    
.update_y_scalar:
    /* Scalar part for remaining columns */
    cmpq %rsi, %r10
    jge .row_done
    
.update_y_scalar_loop:
    vmovsd (%rdx, %r10, 8), %xmm1
    vmulsd %xmm0, %xmm1       /* Multiply by s */
    vaddsd %xmm1, (%r8, %r10, 8)
    vmovsd %xmm1, (%r8, %r10, 8)
    
    incq %r10
    cmpq %rsi, %r10
    jb .update_y_scalar_loop
    
.row_done:
    /* Advance pointers for next row */
    /* rdx += 8*n */
    leaq (%rdx, %rsi, 8), %rdx
    /* r9 += 8 */
    leaq (%r9, 8), %r9
    /* Decrement row counter */
    decq %rdi
    
    testq %rdi, %rdi
    jnz .row_loop
    
.done:
    vzeroupper
    ret

    .size atax, .-atax
