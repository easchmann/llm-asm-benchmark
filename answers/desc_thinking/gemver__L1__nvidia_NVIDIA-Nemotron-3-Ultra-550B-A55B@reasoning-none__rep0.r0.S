.text
.global gemver
.type gemver, @function

gemver:
    /* ------------------------------------------------------------
     * Prologue: save callee‑saved registers that we will clobber.
     * ------------------------------------------------------------ */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Register assignment (System‑V AMD64 calling convention):
     *   rdi = n                (long)
     *   xmm0 = alpha           (double)
     *   xmm1 = beta            (double)
     *   rsi = A                (double *)
     *   rdx = u1               (const double *)
     *   rcx = v1               (const double *)
     *   r8  = u2               (const double *)
     *   r9  = v2               (const double *)
     * Stack arguments (relative to %rsp after the 6 pushes = 48 bytes):
     *   48(%rsp) = w           (double *)
     *   56(%rsp) = x           (double *)
     *   64(%rsp) = y           (const double *)
     *   72(%rsp) = z           (const double *)
     * ------------------------------------------------------------ */

    movq    %rdi, %rbp          /* rbp = n */

    /* scalar copies of alpha / beta – keep in xmm registers */
    movapd  %xmm0, %xmm10       /* xmm10 = alpha */
    movapd  %xmm1, %xmm11       /* xmm11 = beta */

    movq    %rsi, %r12          /* r12 = A */
    movq    %rdx, %r13          /* r13 = u1 */
    movq    %rcx, %r14          /* r14 = v1 */
    movq    %r8,  %r15          /* r15 = u2 */
    /* r9  = v2 (already) */

    movq    48(%rsp), %r8       /* r8  = w */
    movq    56(%rsp), %r9       /* r9  = x */
    movq    64(%rsp), %r10      /* r10 = y */
    movq    72(%rsp), %r11      /* r11 = z */

    /* ============================================================
     * 1) A += u1*v1^T + u2*v2^T        (rank‑2 update)
     * ============================================================ */
    xorq    %rax, %rax          /* i = 0 */
.Louter_rank2:
    cmpq    %rbp, %rax
    jge     .Lrank2_done

    /* broadcast u1[i] and u2[i] */
    vmovsd  (%r13,%rax,8), %xmm0
    vmovsd  (%r15,%rax,8), %xmm1
    vbroadcastsd %xmm0, %ymm0    /* ymm0 = u1[i] x4 */
    vbroadcastsd %xmm1, %ymm1    /* ymm1 = u2[i] x4 */

    leaq    (%r12,%rax,8), %rdx  /* rdx = &A[i][0] */
    xorq    %rcx, %rcx          /* j = 0 */

.Linner_rank2:
    leaq    (%rcx,8), %rsi
    cmpq    %rbp, %rsi
    ja      .Lrank2_tail        /* less than 8 elements left */

    /* load 4 elements of v1 and v2 */
    vmovupd (%r14,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8),  %ymm3   /* r9 = v2 */

    /* load 4 elements of A[i][j..j+3] */
    vmovupd (%rdx,%rcx,8), %ymm4

    /* A += u1[i]*v1 + u2[i]*v2 */
    vfmadd231pd %ymm2, %ymm0, %ymm4
    vfmadd231pd %ymm3, %ymm1, %ymm4

    vmovupd %ymm4, (%rdx,%rcx,8)

    addq    $4, %rcx
    jmp     .Linner_rank2

.Lrank2_tail:
    /* handle remaining 1‑7 elements scalar */
    cmpq    %rbp, %rcx
    jge     .Lnext_i_rank2

    vmovsd  (%r14,%rcx,8), %xmm2
    vmovsd  (%r9,%rcx,8),  %xmm3
    vmovsd  (%rdx,%rcx,8), %xmm4

    vmulsd  %xmm0, %xmm2, %xmm5
    vmulsd  %xmm1, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4

    vmovsd  %xmm4, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lrank2_tail

.Lnext_i_rank2:
    incq    %rax
    jmp     .Louter_rank2

.Lrank2_done:

    /* ============================================================
     * 2) x += beta * A^T * y
     *    We compute column by column.
     * ============================================================ */
    xorq    %rax, %rax          /* i = 0 (column index) */
.Louter_aty:
    cmpq    %rbp, %rax
    jge     .Laty_done

    vxorpd  %ymm0, %ymm0, %ymm0  /* accumulator = 0 (4 lanes) */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rcx, %rcx          /* j = 0 (row index) */
.Linner_aty:
    leaq    (%rcx,8), %rsi
    cmpq    %rbp, %rsi
    ja      .Laty_tail

    /* load 4 y values */
    vmovupd (%r10,%rcx,8), %ymm4    /* y[j..j+3] */

    /* load A[j][i], A[j+1][i], A[j+2][i], A[j+3][i] (strided) */
    /* We gather manually with 4 separate loads – still faster than scalar */
    vmovsd  (%r12,%rcx,8), %xmm5        /* A[j][i]   */
    vmovsd  (%r12,%rcx,8), %xmm6        /* duplicate, will overwrite */
    vmovsd  8(%r12,%rcx,8), %xmm6       /* A[j+1][i] */
    vmovsd  16(%r12,%rcx,8), %xmm7
    vmovsd  24(%r12,%rcx,8), %xmm8

    /* build ymm5 = [A[j][i], A[j+1][i], A[j+2][i], A[j+3][i]] */
    vinsertf128 $0x1, %xmm6, %ymm5, %ymm5
    vinsertf128 $0x1, %xmm7, %ymm5, %ymm5
    vinsertf128 $0x1, %xmm8, %ymm5, %ymm5

    vfmadd231pd %ymm4, %ymm5, %ymm0

    addq    $4, %rcx
    jmp     .Linner_aty

.Laty_tail:
    cmpq    %rbp, %rcx
    jge     .Laty_hadd

    /* scalar tail */
    vmovsd  (%r10,%rcx,8), %xmm4
    vmovsd  (%r12,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     /* accumulate into low lane of ymm0 */
    incq    %rcx
    jmp     .Laty_tail

.Laty_hadd:
    /* horizontal add of ymm0 */
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* multiply by beta and add to x[i] */
    vmulsd  %xmm11, %xmm0, %xmm0
    vaddsd  (%r9,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

    incq    %rax
    jmp     .Louter_aty

.Laty_done:

    /* ============================================================
     * 3) x += z
     * ============================================================ */
    xorq    %rax, %rax
.Ladd_z:
    cmpq    %rbp, %rax
    jge     .Ladd_z_done
    vmovsd  (%r11,%rax,8), %xmm0
    vaddsd  (%r9,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    incq    %rax
    jmp     .Ladd_z
.Ladd_z_done:

    /* ============================================================
     * 4) w += alpha * A * x
     * ============================================================ */
    xorq    %rax, %rax          /* i = 0 (row index) */
.Louter_axy:
    cmpq    %rbp, %rax
    jge     .Laxy_done

    vxorpd  %ymm0, %ymm0, %ymm0  /* accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rcx, %rcx          /* j = 0 */
.Linner_axy:
    leaq    (%rcx,8), %rsi
    cmpq    %rbp, %rsi
    ja      .Laxy_tail

    /* load A[i][j..j+3] */
    vmovupd (%r12,%rax,8), %ymm4
    /* load x[j..j+3] */
    vmovupd (%r9,%rcx,8), %ymm5

    vfmadd231pd %ymm5, %ymm4, %ymm0

    addq    $4, %rcx
    jmp     .Linner_axy

.Laxy_tail:
    cmpq    %rbp, %rcx
    jge     .Laxy_hadd

    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%r9,%rcx,8),  %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rcx
    jmp     .Laxy_tail

.Laxy_hadd:
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmulsd  %xmm10, %xmm0, %xmm0
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)

    incq    %rax
    jmp     .Louter_axy

.Laxy_done:

    /* ------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
