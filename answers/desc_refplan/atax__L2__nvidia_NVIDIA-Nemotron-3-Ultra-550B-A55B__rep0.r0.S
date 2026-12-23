.section .text
.globl atax
.type atax, @function
atax:
    /* Arguments:
     *   rdi = m
     *   rsi = n
     *   rdx = A (row-major, leading dimension n)
     *   rcx = x
     *   r8  = y (output, length n)
     *   r9  = tmp (scratch, length m)
     */

    /* Compute row stride in bytes: 8 * n */
    mov     rax, rsi
    shl     rax, 3                  /* rax = 8*n */

    /* n_vec = n & -4 (largest multiple of 4 <= n) */
    mov     r11, rsi
    and     r11, -4                 /* r11 = n_vec */

    /* Clear y to zero */
    vxorpd  ymm0, ymm0, ymm0        /* ymm0 = 0 */
    xor     r10, r10                /* r10 = column index j */

.Lclear_y_vec:
    cmp     r10, r11
    jge     .Lclear_y_scalar
    vmovupd [r8 + r10*8], ymm0      /* store 4 zeros */
    add     r10, 4
    jmp     .Lclear_y_vec

.Lclear_y_scalar:
    cmp     r10, rsi
    jge     .Lrow_loop
    mov     QWORD PTR [r8 + r10*8], 0
    inc     r10
    jmp     .Lclear_y_scalar

/* Main loop over rows i = 0 .. m-1 */
.Lrow_loop:
    test    rdi, rdi
    jz      .Lend

    /* Dot product s = A[i,:] * x */
    vxorpd  ymm3, ymm3, ymm3        /* vector accumulator (4 partial sums) */
    vxorpd  xmm4, xmm4, xmm4        /* scalar accumulator */
    xor     r10, r10                /* j = 0 */

.Ldot_vec:
    cmp     r10, r11
    jge     .Ldot_scalar
    vmovupd ymm1, [rdx + r10*8]     /* load A[i, j..j+3] */
    vmovupd ymm2, [rcx + r10*8]     /* load x[j..j+3] */
    vmulpd  ymm1, ymm1, ymm2        /* multiply */
    vaddpd  ymm3, ymm3, ymm1        /* accumulate */
    add     r10, 4
    jmp     .Ldot_vec

.Ldot_scalar:
    cmp     r10, rsi
    jge     .Ldot_hsum
    vmovsd  xmm1, [rdx + r10*8]     /* A[i,j] */
    vmovsd  xmm2, [rcx + r10*8]     /* x[j] */
    vmulsd  xmm1, xmm1, xmm2        /* product */
    vaddsd  xmm4, xmm4, xmm1        /* scalar sum */
    inc     r10
    jmp     .Ldot_scalar

.Ldot_hsum:
    /* Horizontal sum of 4 lanes in ymm3 -> xmm3 */
    vextractf128 xmm5, ymm3, 1      /* upper 2 lanes */
    vaddpd  xmm3, xmm3, xmm5        /* add upper to lower */
    vhaddpd xmm3, xmm3, xmm3        /* hadd: xmm3[0] = sum of all 4 lanes */
    vaddsd  xmm3, xmm3, xmm4        /* add scalar tail */
    vmovsd  [r9], xmm3              /* tmp[i] = s */

    /* Update y: y += s * A[i,:]^T */
    vmovddup ymm4, xmm3             /* broadcast s to 4 lanes */
    xor     r10, r10                /* j = 0 */

.Lupdate_vec:
    cmp     r10, r11
    jge     .Lupdate_scalar
    vmovupd ymm1, [rdx + r10*8]     /* A[i, j..j+3] */
    vmovupd ymm2, [r8 + r10*8]      /* y[j..j+3] */
    vmulpd  ymm1, ymm1, ymm4        /* A * s */
    vaddpd  ymm2, ymm2, ymm1        /* y += A*s */
    vmovupd [r8 + r10*8], ymm2      /* store y */
    add     r10, 4
    jmp     .Lupdate_vec

.Lupdate_scalar:
    cmp     r10, rsi
    jge     .Lrow_advance
    vmovsd  xmm1, [rdx + r10*8]     /* A[i,j] */
    vmulsd  xmm1, xmm1, xmm3        /* A[i,j] * s */
    vaddsd  xmm1, xmm1, [r8 + r10*8]/* + y[j] */
    vmovsd  [r8 + r10*8], xmm1      /* store y[j] */
    inc     r10
    jmp     .Lupdate_scalar

.Lrow_advance:
    add     rdx, rax                /* advance to next row of A */
    add     r9, 8                   /* advance tmp pointer */
    dec     rdi                     /* m-- */
    jnz     .Lrow_loop

.Lend:
    vzeroupper
    ret

.size atax, .-atax
