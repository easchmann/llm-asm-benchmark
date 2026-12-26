.text
.globl atax
.type atax, @function
atax:
    /* Arguments:
     *   rdi = m (rows)
     *   rsi = n (cols)
     *   rdx = A (matrix, row-major)
     *   rcx = x (vector)
     *   r8  = y (output vector)
     *   r9  = tmp (scratch, length m)
     */

    /* r11 = n rounded down to multiple of 4 */
    mov     %rsi, %r11
    and     $ -4, %r11

    /* Clear y to zero */
    xor     %r10, %r10                /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0       /* zero vector */
.Lclear_y_vec:
    cmp     %r11, %r10
    jge     .Lclear_y_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    add     $4, %r10
    jmp     .Lclear_y_vec
.Lclear_y_scalar:
    cmp     %rsi, %r10
    jge     .Lclear_y_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    add     $1, %r10
    jmp     .Lclear_y_scalar
.Lclear_y_done:

    /* Main loop over rows i = 0 .. m-1 */
.Lrow_loop:
    /* Dot product: s = sum_j A[i][j] * x[j] */
    vxorpd  %ymm0, %ymm0, %ymm0       /* accumulator = 0 */
    xor     %r10, %r10                /* j = 0 */

    /* Vectorized part (4 doubles per iteration) */
.Ldot_vec:
    cmp     %r11, %r10
    jge     .Ldot_scalar
    vmovupd (%rdx,%r10,8), %ymm1      /* load A[i][j..j+3] */
    vmovupd (%rcx,%r10,8), %ymm2      /* load x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1       /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0       /* accumulate */
    add     $4, %r10
    jmp     .Ldot_vec

    /* Horizontal sum of the 4 lanes in ymm0 */
.Ldot_scalar:
    vhaddpd %ymm0, %ymm0, %ymm0       /* ymm0 = [a0+a1, a0+a1, a2+a3, a2+a3] */
    vextractf128 $1, %ymm0, %xmm1     /* xmm1 = high 128 bits (a2+a3) */
    vaddpd  %xmm1, %xmm0, %xmm0       /* xmm0 = [sum, sum] */

    /* Scalar remainder loop */
    cmp     %rsi, %r10
    jge     .Ldot_done
.Ldot_scalar_loop:
    vmovsd  (%rdx,%r10,8), %xmm1      /* A[i][j] */
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       /* accumulate into low 64 bits of xmm0 */
    add     $1, %r10
    cmp     %rsi, %r10
    jl      .Ldot_scalar_loop

.Ldot_done:
    vmovsd  %xmm0, (%r9)              /* tmp[i] = s */

    /* Update y: y[j] += A[i][j] * s */
    vbroadcastsd (%r9), %ymm3         /* broadcast s to 4 lanes */
    xor     %r10, %r10                /* j = 0 */

    /* Vectorized part */
.Ly_vec:
    cmp     %r11, %r10
    jge     .Ly_scalar
    vmovupd (%rdx,%r10,8), %ymm4      /* load A[i][j..j+3] */
    vmulpd  %ymm3, %ymm4, %ymm4       /* multiply by s */
    vmovupd (%r8,%r10,8), %ymm5       /* load y[j..j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5       /* add */
    vmovupd %ymm5, (%r8,%r10,8)       /* store y[j..j+3] */
    add     $4, %r10
    jmp     .Ly_vec

    /* Scalar remainder loop */
.Ly_scalar:
    cmp     %rsi, %r10
    jge     .Ly_done
.Ly_scalar_loop:
    vmovsd  (%rdx,%r10,8), %xmm4      /* A[i][j] */
    vmulsd  %xmm3, %xmm4, %xmm4       /* multiply by s (low lane of ymm3) */
    vaddsd  (%r8,%r10,8), %xmm4, %xmm4 /* add y[j] */
    vmovsd  %xmm4, (%r8,%r10,8)       /* store y[j] */
    add     $1, %r10
    cmp     %rsi, %r10
    jl      .Ly_scalar_loop

.Ly_done:
    /* Advance to next row */
    lea     (%rdx,%rsi,8), %rdx       /* A += n * 8 (next row) */
    add     $8, %r9                   /* tmp += 8 */
    dec     %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret

.size atax, .-atax
