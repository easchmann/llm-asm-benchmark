.section .text
.global atax
.type atax, @function
atax:
    /* ------------------------------------------------------------
     * Argument registers (System V AMD64 ABI):
     *   rdi = m (rows)
     *   rsi = n (cols)
     *   rdx = A (matrix, row-major, m*n doubles)
     *   rcx = x (vector, n doubles)
     *   r8  = y (output vector, n doubles)
     *   r9  = tmp (scratch, m doubles)
     * ------------------------------------------------------------ */

    pushq   %rbx                    /* save callee-saved rbx */
    movq    %rsi, %rbx
    subq    $4, %rbx                /* rbx = n - 4 (signed bound for vector loops) */

    /* ============================================================
     * Phase 1: tmp = A * x   (tmp length m)
     * ------------------------------------------------------------ */
    xorq    %r10, %r10              /* i = 0 */
.L_outer1:
    cmpq    %rdi, %r10
    jge     .L_outer1_done          /* if i >= m, done */

    /* row_base = A + i * n * 8 */
    movq    %r10, %rax
    imulq   %rsi, %rax              /* rax = i * n */
    leaq    (%rdx,%rax,8), %rax     /* rax = A + i*n*8 (row_base) */

    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0 */
    xorq    %r11, %r11              /* j = 0 */

    /* Vectorized inner loop: j = 0 .. n-4 step 4 */
.L_inner1_vec:
    cmpq    %rbx, %r11
    jg      .L_inner1_vec_done      /* if j > n-4, exit vector loop */

    vmovupd (%rax,%r11,8), %ymm2    /* load 4 doubles from A row */
    vmovupd (%rcx,%r11,8), %ymm3    /* load 4 doubles from x */
    vmulpd  %ymm3, %ymm2, %ymm2     /* ymm2 = A_row * x */
    vaddpd  %ymm2, %ymm0, %ymm0     /* accumulate */

    addq    $4, %r11                /* j += 4 */
    jmp     .L_inner1_vec
.L_inner1_vec_done:

    /* Horizontal sum of ymm0 (4 doubles) -> scalar */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits (elements 2,3) */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [e0+e2, e1+e3] */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0 = [sum, sum] */
    vmovsd  %xmm0, (%r9,%r10,8)     /* store tmp[i] */

    /* Scalar remainder loop for n % 4 elements */
    /* r11 already equals n & ~3 */
.L_inner1_scalar:
    cmpq    %rsi, %r11
    jge     .L_inner1_scalar_done
    vmovsd  (%rax,%r11,8), %xmm2    /* A[i*n + j] */
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm2
    vaddsd  (%r9,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)
    incq    %r11
    jmp     .L_inner1_scalar
.L_inner1_scalar_done:

    incq    %r10
    jmp     .L_outer1
.L_outer1_done:

    /* ============================================================
     * Phase 2a: Zero y (length n)
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11
.L_zero_vec:
    cmpq    %rbx, %r11
    jg      .L_zero_vec_done
    vmovupd %ymm0, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .L_zero_vec
.L_zero_vec_done:
    /* r11 already equals n & ~3 */
.L_zero_scalar:
    cmpq    %rsi, %r11
    jge     .L_zero_scalar_done
    vmovsd  %xmm0, (%r8,%r11,8)
    incq    %r11
    jmp     .L_zero_scalar
.L_zero_scalar_done:

    /* ============================================================
     * Phase 2b: y += tmp[i] * A[i,:]   (outer product accumulation)
     * ------------------------------------------------------------ */
    xorq    %r10, %r10              /* i = 0 */
.L_outer2:
    cmpq    %rdi, %r10
    jge     .L_outer2_done

    /* Broadcast tmp[i] to ymm1 */
    vbroadcastsd (%r9,%r10,8), %ymm1

    /* row_base = A + i * n * 8 */
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %rax     /* rax = A + i*n*8 (row_base) */

    /* Vectorized inner loop */
    xorq    %r11, %r11
.L_inner2_vec:
    cmpq    %rbx, %r11
    jg      .L_inner2_vec_done

    vmovupd (%rax,%r11,8), %ymm2    /* load 4 doubles from A row */
    vmulpd  %ymm1, %ymm2, %ymm2     /* multiply by tmp[i] */
    vmovupd (%r8,%r11,8), %ymm3     /* load y[j..j+3] */
    vaddpd  %ymm2, %ymm3, %ymm3     /* accumulate */
    vmovupd %ymm3, (%r8,%r11,8)     /* store back */

    addq    $4, %r11
    jmp     .L_inner2_vec
.L_inner2_vec_done:

    /* Scalar remainder */
    /* r11 already equals n & ~3 */
.L_inner2_scalar:
    cmpq    %rsi, %r11
    jge     .L_inner2_scalar_done

    vmovsd  (%rax,%r11,8), %xmm2    /* A[i*n + j] */
    vmulsd  %xmm1, %xmm2, %xmm2     /* * tmp[i] */
    vaddsd  (%r8,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r11,8)

    incq    %r11
    jmp     .L_inner2_scalar
.L_inner2_scalar_done:

    incq    %r10
    jmp     .L_outer2
.L_outer2_done:

    /* Clean up AVX upper state before return */
    vzeroupper
    popq    %rbx                    /* restore callee-saved */
    ret
.size atax, .-atax
