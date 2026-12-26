.section .text
.globl atax
.type atax, @function
atax:
    /* System V AMD64 calling convention:
     *   rdi = m (rows)
     *   rsi = n (columns)
     *   rdx = A (row-major, leading dimension n)
     *   rcx = x (input vector, length n)
     *   r8  = y (output vector, length n)
     *   r9  = tmp (scratch space, length m)
     */

    /* Compute row stride in bytes: 8 * n */
    movq    %rsi, %rax
    salq    $3, %rax                  /* %rax = 8*n */

    /* n_vec = n & -4 (largest multiple of 4 <= n) */
    movq    %rsi, %r11
    andq    $-4, %r11                 /* %r11 = n_vec */

    /* Clear y to zero */
    vxorpd  %ymm0, %ymm0, %ymm0       /* %ymm0 = 0 */
    xorq    %r10, %r10                /* %r10 = column index j */

.Lclear_y_vec:
    cmpq    %r10, %r11
    jge     .Lclear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)     /* store 4 zeros */
    addq    $4, %r10
    jmp     .Lclear_y_vec

.Lclear_y_scalar:
    cmpq    %r10, %rsi
    jge     .Lrow_loop
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %r10, 8)     /* store one zero */
    incq    %r10
    jmp     .Lclear_y_scalar

/* Main loop over rows i = 0 .. m-1 */
.Lrow_loop:
    testq   %rdi, %rdi
    jz      .Lend

    /* Dot product s = A[i,:] * x */
    vxorpd  %ymm3, %ymm3, %ymm3       /* vector accumulator (4 partial sums) */
    vxorpd  %xmm4, %xmm4, %xmm4       /* scalar accumulator */
    xorq    %r10, %r10                /* j = 0 */

.Ldot_vec:
    cmpq    %r10, %r11
    jge     .Ldot_scalar
    vmovupd (%rdx, %r10, 8), %ymm1    /* load A[i, j..j+3] */
    vmovupd (%rcx, %r10, 8), %ymm2    /* load x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1       /* multiply */
    vaddpd  %ymm1, %ymm3, %ymm3       /* accumulate */
    addq    $4, %r10
    jmp     .Ldot_vec

.Ldot_scalar:
    cmpq    %r10, %rsi
    jge     .Ldot_hsum
    vmovsd  (%rdx, %r10, 8), %xmm1    /* A[i,j] */
    vmovsd  (%rcx, %r10, 8), %xmm2    /* x[j] */
    vmulsd  %xmm2, %xmm1, %xmm1       /* product */
    vaddsd  %xmm1, %xmm4, %xmm4       /* scalar sum */
    incq    %r10
    jmp     .Ldot_scalar

.Ldot_hsum:
    /* Horizontal sum of 4 lanes in %ymm3 -> %xmm3 */
    vextractf128 $1, %ymm3, %xmm5     /* upper 2 lanes */
    vaddpd  %xmm5, %xmm3, %xmm3       /* add upper to lower */
    vhaddpd %xmm3, %xmm3, %xmm3       /* hadd: sum of all 4 lanes */
    vaddsd  %xmm4, %xmm3, %xmm3       /* add scalar tail */
    vmovsd  %xmm3, (%r9)              /* tmp[i] = s */

    /* Update y: y += s * A[i,:]^T */
    vbroadcastsd %xmm3, %ymm4         /* broadcast s to 4 lanes (AVX2) */
    xorq    %r10, %r10                /* j = 0 */

.Lupdate_vec:
    cmpq    %r10, %r11
    jge     .Lupdate_scalar
    vmovupd (%rdx, %r10, 8), %ymm1    /* A[i, j..j+3] */
    vmovupd (%r8, %r10, 8), %ymm2     /* y[j..j+3] */
    vmulpd  %ymm4, %ymm1, %ymm1       /* A * s */
    vaddpd  %ymm1, %ymm2, %ymm2       /* y += A*s */
    vmovupd %ymm2, (%r8, %r10, 8)     /* store y */
    addq    $4, %r10
    jmp     .Lupdate_vec

.Lupdate_scalar:
    cmpq    %r10, %rsi
    jge     .Lrow_advance
    vmovsd  (%rdx, %r10, 8), %xmm1    /* A[i,j] */
    vmulsd  %xmm3, %xmm1, %xmm1       /* A[i,j] * s */
    vaddsd  (%r8, %r10, 8), %xmm1, %xmm1 /* + y[j] */
    vmovsd  %xmm1, (%r8, %r10, 8)     /* store y[j] */
    incq    %r10
    jmp     .Lupdate_scalar

.Lrow_advance:
    addq    %rax, %rdx                /* advance to next row of A */
    addq    $8, %r9                   /* advance tmp pointer */
    decq    %rdi                      /* m-- */
    jnz     .Lrow_loop

.Lend:
    vzeroupper
    ret

.size atax, .-atax
