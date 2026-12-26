.section .text
.globl atax
.type atax, @function

atax:
    /* rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */

    /* Compute n rounded down to a multiple of 4 */
    mov     r11, rsi
    and     r11, -4                 /* r11 = n & -4 */

    /* Clear y[0..n-1] to zero */
    xor     r10, r10                /* j = 0 */
    vxorpd  ymm0, ymm0, ymm0        /* zero vector */
.L_clear_y_vec:
    cmp     r10, r11
    jae     .L_clear_y_scalar
    vmovupd [r8 + 8*r10], ymm0
    add     r10, 4
    jmp     .L_clear_y_vec
.L_clear_y_scalar:
    cmp     r10, rsi
    jae     .L_rows
    vxorpd  xmm1, xmm1, xmm1
    vmovsd  [r8 + 8*r10], xmm1
    inc     r10
    jmp     .L_clear_y_scalar

.L_rows:
    /* Outer loop over rows i = 0..m-1 */
    /* rdx points to current row of A, r9 points to tmp[i] */
    test    rdi, rdi
    jz      .L_done

.L_row_loop:
    /* Dot product: s = sum_j A[i][j] * x[j] */
    vxorpd  ymm0, ymm0, ymm0        /* vector accumulator */
    xor     r10, r10                /* j = 0 */

    /* Vectorized part (4 doubles per iteration) */
.L_dot_vec:
    cmp     r10, r11
    jae     .L_dot_scalar
    vmovupd ymm1, [rdx + 8*r10]     /* A[i][j..j+3] */
    vmovupd ymm2, [rcx + 8*r10]     /* x[j..j+3] */
    vmulpd  ymm3, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm3
    add     r10, 4
    jmp     .L_dot_vec

    /* Horizontal sum of ymm0 into xmm0 (low 64 bits) */
.L_dot_scalar:
    vextractf128 xmm1, ymm0, 1      /* upper half */
    vaddpd  xmm0, xmm0, xmm1        /* add upper to lower */
    vhaddpd xmm0, xmm0, xmm0        /* horizontal add: xmm0[0] = sum of all 4 */

    /* Remaining scalar columns */
.L_dot_scalar_loop:
    cmp     r10, rsi
    jae     .L_store_tmp
    vmovsd  xmm1, [rdx + 8*r10]     /* A[i][j] */
    vmulsd  xmm1, xmm1, [rcx + 8*r10]  /* * x[j] */
    vaddsd  xmm0, xmm0, xmm1
    inc     r10
    jmp     .L_dot_scalar_loop

    /* Store dot product to tmp[i] */
.L_store_tmp:
    vmovsd  [r9], xmm0

    /* Update y: y[j] += A[i][j] * s */
    /* Broadcast s to a vector register */
    vbroadcastsd ymm1, [r9]         /* ymm1 = {s,s,s,s} */
    xor     r10, r10                /* j = 0 */

    /* Vectorized part */
.L_update_y_vec:
    cmp     r10, r11
    jae     .L_update_y_scalar
    vmovupd ymm2, [rdx + 8*r10]     /* A[i][j..j+3] */
    vmulpd  ymm3, ymm2, ymm1        /* A[i][j..j+3] * s */
    vmovupd ymm4, [r8 + 8*r10]      /* y[j..j+3] */
    vaddpd  ymm4, ymm4, ymm3
    vmovupd [r8 + 8*r10], ymm4
    add     r10, 4
    jmp     .L_update_y_vec

    /* Scalar part */
.L_update_y_scalar:
    cmp     r10, rsi
    jae     .L_next_row
    vmovsd  xmm2, [rdx + 8*r10]     /* A[i][j] */
    vmulsd  xmm2, xmm2, xmm0        /* * s (xmm0 still holds s) */
    vaddsd  xmm2, xmm2, [r8 + 8*r10]  /* + y[j] */
    vmovsd  [r8 + 8*r10], xmm2
    inc     r10
    jmp     .L_update_y_scalar

    /* Advance to next row */
.L_next_row:
    lea     rdx, [rdx + 8*rsi]      /* rdx += 8*n (next row) */
    add     r9, 8                   /* tmp++ */
    dec     rdi
    jnz     .L_row_loop

.L_done:
    vzeroupper
    ret

.size atax, .-atax
