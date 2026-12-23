.section .text
.globl atax
.type atax, @function

atax:
    /* rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */

    /* Compute n rounded down to a multiple of 4 */
    movq    %rsi, %r11
    andq    $-4, %r11                 /* r11 = n & -4 */

    /* Clear y[0..n-1] to zero */
    xorq    %r10, %r10                /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0       /* zero vector */
.L_clear_y_vec:
    cmpq    %r11, %r10
    jae     .L_clear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)
    addq    $4, %r10
    jmp     .L_clear_y_vec
.L_clear_y_scalar:
    cmpq    %rsi, %r10
    jae     .L_rows
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %r10, 8)
    incq    %r10
    jmp     .L_clear_y_scalar

.L_rows:
    /* Outer loop over rows i = 0..m-1 */
    /* rdx points to current row of A, r9 points to tmp[i] */
    testq   %rdi, %rdi
    jz      .L_done

.L_row_loop:
    /* Dot product: s = sum_j A[i][j] * x[j] */
    vxorpd  %ymm0, %ymm0, %ymm0       /* vector accumulator */
    xorq    %r10, %r10                /* j = 0 */

    /* Vectorized part (4 doubles per iteration) */
.L_dot_vec:
    cmpq    %r11, %r10
    jae     .L_dot_scalar
    vmovupd (%rdx, %r10, 8), %ymm1    /* A[i][j..j+3] */
    vmovupd (%rcx, %r10, 8), %ymm2    /* x[j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .L_dot_vec

    /* Horizontal sum of ymm0 into xmm0 (low 64 bits) */
.L_dot_scalar:
    vextractf128 $1, %ymm0, %xmm1     /* upper half */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add upper to lower */
    vhaddpd %xmm0, %xmm0, %xmm0       /* horizontal add: xmm0[0] = sum of all 4 */

    /* Remaining scalar columns */
.L_dot_scalar_loop:
    cmpq    %rsi, %r10
    jae     .L_store_tmp
    vmovsd  (%rdx, %r10, 8), %xmm1    /* A[i][j] */
    vmulsd  (%rcx, %r10, 8), %xmm1, %xmm1  /* * x[j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .L_dot_scalar_loop

    /* Store dot product to tmp[i] */
.L_store_tmp:
    vmovsd  %xmm0, (%r9)

    /* Update y: y[j] += A[i][j] * s */
    /* Broadcast s to a vector register */
    vbroadcastsd (%r9), %ymm1         /* ymm1 = {s,s,s,s} */
    xorq    %r10, %r10                /* j = 0 */

    /* Vectorized part */
.L_update_y_vec:
    cmpq    %r11, %r10
    jae     .L_update_y_scalar
    vmovupd (%rdx, %r10, 8), %ymm2    /* A[i][j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm3       /* A[i][j..j+3] * s */
    vmovupd (%r8, %r10, 8), %ymm4     /* y[j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %r10, 8)
    addq    $4, %r10
    jmp     .L_update_y_vec

    /* Scalar part */
.L_update_y_scalar:
    cmpq    %rsi, %r10
    jae     .L_next_row
    vmovsd  (%rdx, %r10, 8), %xmm2    /* A[i][j] */
    vmulsd  %xmm0, %xmm2, %xmm2       /* * s (xmm0 still holds s) */
    vaddsd  (%r8, %r10, 8), %xmm2, %xmm2  /* + y[j] */
    vmovsd  %xmm2, (%r8, %r10, 8)
    incq    %r10
    jmp     .L_update_y_scalar

    /* Advance to next row */
.L_next_row:
    leaq    (%rdx, %rsi, 8), %rdx     /* rdx += 8*n (next row) */
    addq    $8, %r9                   /* tmp++ */
    decq    %rdi
    jnz     .L_row_loop

.L_done:
    vzeroupper
    ret

.size atax, .-atax
