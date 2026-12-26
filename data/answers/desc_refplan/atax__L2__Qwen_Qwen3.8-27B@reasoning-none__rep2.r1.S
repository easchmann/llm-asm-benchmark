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
     * Arguments:
     *   rdi = m
     *   rsi = n
     *   rdx = A (base pointer)
     *   rcx = x
     *   r8  = y
     *   r9  = tmp
     *
     * We need to:
     * 1. Clear y (since its initial contents are undefined)
     * 2. Compute tmp = A * x (length m)
     * 3. Compute y = A^T * tmp (length n)
     */
    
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
     * 
     * We'll use ymm registers for vector operations
     * All 6 arguments arrive in registers, no stack needed
     */
    
    /* Step 1: Clear y (n doubles) */
    /* y must be zeroed since its initial contents are undefined */
    
    /* Compute n & -4 */
    mov r11, rsi
    and r11, -4
    
    /* Vector part of clearing y: 4 doubles at a time */
    mov r10, 0
    test r11, r11
    jz .clear_y_scalar
    
.clear_y_vec:
    vmovupd ymm0, [r8 + r10*8]  /* This loads 4 doubles, but we want to store zeros */
    /* Actually, let's just store zeros directly */
    vpxor ymm0, ymm0, ymm0
    vmovupd [r8 + r10*8], ymm0
    
    add r10, 4
    cmp r10, r11
    jb .clear_y_vec
    
.clear_y_scalar:
    /* Scalar part of clearing y */
    test r10, r10
    jne .clear_y_scalar_loop
    
    /* If r10 == 0, we need to clear all n elements */
    mov r10, 0
    
.clear_y_scalar_loop:
    cmp r10, rsi
    jge .step2_start
    
    vpxor xmm0, xmm0, xmm0
    vmovsd [r8 + r10*8], xmm0
    inc r10
    jmp .clear_y_scalar_loop
    
.step2_start:
    /* Step 2: For each row i (0 to m-1):
     *   a. Compute dot product s = sum_j A[i][j] * x[j]
     *   b. Store s to tmp[i]
     *   c. Update y[j] += A[i][j] * s for all j
     */
    
    /* rdx = A + 8*n*i, r9 = tmp + 8*i */
    /* rdi = m (remaining rows) */
    
    test rdi, rdi
    jz .done
    
.row_loop:
    /* Compute dot product of A[i,:] and x */
    
    /* Vector part: process 4 columns at a time */
    vpxor ymm0, ymm0, ymm0
    
    /* r10 = column index within current row */
    mov r10, 0
    test r11, r11
    jz .scalar_dot
    
.vec_dot:
    /* Load 4 doubles from A[i][j..j+3] and x[j..j+3] */
    /* A[i][j] = rdx + j*8 */
    /* x[j] = rcx + j*8 */
    
    vmovupd ymm1, [rdx + r10*8]
    vmovupd ymm2, [rcx + r10*8]
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    
    add r10, 4
    cmp r10, r11
    jb .vec_dot
    
    /* Sum the 4 lanes of ymm0 into one scalar */
    /* ymm0 = [s0, s1, s2, s3] */
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    /* xmm0 = [s0+s2, s1+s3] */
    
    /* Add the two elements of xmm0 */
    vmovshdup xmm1, xmm0   /* xmm1 = [s1+s3, s1+s3] */
    vaddsd xmm0, xmm0, xmm1  /* xmm0 low = (s0+s2) + (s1+s3) = sum */
    
    /* Now handle scalar part for remaining columns (n - r11) */
    test r10, r10
    jne .scalar_dot_done
    
    /* If r11 == 0, r10 == 0, so we process all n columns in scalar */
    
.scalar_dot:
    /* Add remaining scalar elements */
    /* r10 points to the next column to process */
    cmp r10, rsi
    jge .scalar_dot_done
    
.scalar_dot_loop:
    vmovsd xmm1, [rdx + r10*8]
    vmovsd xmm2, [rcx + r10*8]
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    
    inc r10
    cmp r10, rsi
    jb .scalar_dot_loop
    
.scalar_dot_done:
    /* The dot product is in xmm0 low double */
    
    /* Store to tmp[i] at r9 */
    vmovsd [r9], xmm0
    
    /* Step 3: Update y[j] += A[i][j] * s for all j */
    /* s is stored in tmp[i] at r9, and also in xmm0 low double */
    
    /* Vector part: process 4 columns at a time */
    mov r10, 0
    test r11, r11
    jz .update_y_scalar
    
.update_y_vec:
    /* Load A[i][j..j+3] */
    vmovupd ymm1, [rdx + r10*8]
    
    /* Load s (the dot product) - broadcast it to all 4 lanes */
    /* s is in tmp[i] at r9 */
    vmovupd ymm2, [r9]     /* ymm2 = [s, s, s, s]? No, this loads 4 doubles from tmp */
    
    /* Actually, we need to broadcast the scalar s to all 4 lanes */
    /* Let me load just the scalar and broadcast it */
    vmovsd xmm2, [r9]       /* xmm2 low = s */
    vpbroadcastq ymm2, xmm2 /* ymm2 = [s, s, s, s] */
    
    /* Multiply A[i][j..j+3] by s */
    vmulpd ymm1, ymm1, ymm2
    
    /* Load current y[j..j+3] */
    vmovupd ymm3, [r8 + r10*8]
    
    /* Add and store */
    vaddpd ymm3, ymm3, ymm1
    vmovupd [r8 + r10*8], ymm3
    
    add r10, 4
    cmp r10, r11
    jb .update_y_vec
    
.update_y_scalar:
    /* Scalar part for remaining columns */
    cmp r10, rsi
    jge .row_done
    
.update_y_scalar_loop:
    vmovsd xmm1, [rdx + r10*8]
    vmulsd xmm1, xmm1, xmm0   /* Multiply by s */
    vaddsd xmm1, [r8 + r10*8], xmm1
    vmovsd [r8 + r10*8], xmm1
    
    inc r10
    cmp r10, rsi
    jb .update_y_scalar_loop
    
.row_done:
    /* Advance pointers for next row */
    /* rdx += 8*n */
    lea rdx, [rdx + rsi*8]
    /* r9 += 8 */
    lea r9, [r9 + 8]
    /* Decrement row counter */
    dec rdi
    
    test rdi, rdi
    jnz .row_loop
    
.done:
    vzeroupper
    ret

    .size atax, .-atax
