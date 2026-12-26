/* gemver.S - AVX2 implementation of the gemver kernel */

.text
.global gemver
.type gemver, @function

gemver:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %rbp

    /* ---------- Argument register mapping ---------- */
    /* Integer/pointer args in registers (System V AMD64) */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = A (base) */
    /* rdx = u1, rcx = v1, r8 = u2, r9 = v2 - keep in place for Loop 1 */

    /* Floating-point args */
    vmovapd %xmm0, %xmm2      /* xmm2 = alpha (copy full xmm) */
    vmovapd %xmm1, %xmm3      /* xmm3 = beta  (copy full xmm) */

    /* Stack arguments: w, x, y, z at [rsp+56], [rsp+64], [rsp+72], [rsp+80] */
    movq    56(%rsp), %rdi    /* w */
    movq    64(%rsp), %rsi    /* x */
    movq    72(%rsp), %r10    /* y */
    movq    80(%rsp), %r11    /* z */
    movq    %rdi, %r14        /* r14 = w */
    movq    %rsi, %r15        /* r15 = x */
    movq    %r10, %rbx        /* rbx = y */
    movq    %r11, %rbp        /* rbp = z */

    /* Precompute constants */
    movq    %r12, %r11        /* r11 = n */
    shlq    $3, %r11          /* r11 = row_stride = n * 8 (bytes) */
    movq    %r12, %rdi
    andq    $-4, %rdi         /* rdi = vector_limit = n & -4 (multiple of 4) */

    /* ============================================================
     * Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ============================================================ */
    movq    %r13, %rsi        /* rsi = row_ptr = A */
    xorq    %rax, %rax        /* i = 0 */

.L1_outer:
    /* Broadcast u1[i] and u2[i] to YMM registers */
    vmovsd  (%rdx,%rax,8), %xmm0      /* load u1[i] */
    vbroadcastsd %xmm0, %ymm0         /* ymm0 = u1[i] * 4 */
    vmovsd  (%r8,%rax,8), %xmm1       /* load u2[i] */
    vbroadcastsd %xmm1, %ymm1         /* ymm1 = u2[i] * 4 */

    xorq    %r10, %r10        /* j = 0 */
    testq   %rdi, %rdi
    jz      .L1_scalar

.L1_vector:
    /* Load v1[j:j+3] and v2[j:j+3] */
    vmovupd (%rcx,%r10,8), %ymm2      /* v1 */
    vmovupd (%r9,%r10,8), %ymm3       /* v2 */

    /* ymm4 = u1[i]*v1 + u2[i]*v2 */
    vmulpd  %ymm2, %ymm0, %ymm4       /* ymm4 = u1[i] * v1 */
    vfmadd231pd %ymm3, %ymm1, %ymm4   /* ymm4 += u2[i] * v2 */

    /* Load A[i][j:j+3], add, store */
    vmovupd (%rsi,%r10,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%r10,8)

    addq    $4, %r10
    cmpq    %rdi, %r10
    jb      .L1_vector

.L1_scalar:
    cmpq    %r12, %r10
    jae     .L1_next_i

.L1_scalar_loop:
    /* Scalar remainder: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    vmovsd  (%rcx,%r10,8), %xmm4      /* v1[j] */
    vmovsd  (%r9,%r10,8), %xmm5       /* v2[j] */
    vmulsd  %xmm4, %xmm0, %xmm4       /* u1[i] * v1[j] */
    vfmadd231sd %xmm5, %xmm1, %xmm4   /* += u2[i] * v2[j] */
    vmovsd  (%rsi,%r10,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi,%r10,8)
    incq    %r10
    cmpq    %r12, %r10
    jb      .L1_scalar_loop

.L1_next_i:
    addq    %r11, %rsi        /* row_ptr += row_stride */
    incq    %rax
    cmpq    %r12, %rax
    jb      .L1_outer

    /* ============================================================
     * Loop 2: x[i] += beta * sum_j A[j][i] * y[j]
     * Reordered as row-wise update: for each j, x[i] += beta*y[j]*A[j][i]
     * ============================================================ */
    movq    %r13, %rsi        /* rsi = row_ptr = A */
    xorq    %rax, %rax        /* j = 0 */

.L2_outer:
    /* Load y[j], multiply by beta, broadcast to ymm0 */
    vmovsd  (%rbx,%rax,8), %xmm0      /* y[j] */
    vmulsd  %xmm3, %xmm0, %xmm0       /* beta * y[j] */
    vbroadcastsd %xmm0, %ymm0         /* ymm0 = beta*y[j] * 4 */

    xorq    %r10, %r10        /* i = 0 */
    testq   %rdi, %rdi
    jz      .L2_scalar

.L2_vector:
    /* Load A[j][i:i+3] and x[i:i+3] */
    vmovupd (%rsi,%r10,8), %ymm1      /* A row j, columns i..i+3 */
    vmovupd (%r15,%r10,8), %ymm2      /* x[i:i+3] */

    /* x += beta*y[j]*A */
    vfmadd231pd %ymm1, %ymm0, %ymm2   /* ymm2 += ymm0 * ymm1 */
    vmovupd %ymm2, (%r15,%r10,8)      /* store x */

    addq    $4, %r10
    cmpq    %rdi, %r10
    jb      .L2_vector

.L2_scalar:
    cmpq    %r12, %r10
    jae     .L2_next_j

.L2_scalar_loop:
    vmovsd  (%rsi,%r10,8), %xmm1      /* A[j][i] */
    vmovsd  (%r15,%r10,8), %xmm2      /* x[i] */
    vfmadd231sd %xmm1, %xmm0, %xmm2   /* x[i] += beta*y[j]*A[j][i] */
    vmovsd  %xmm2, (%r15,%r10,8)
    incq    %r10
    cmpq    %r12, %r10
    jb      .L2_scalar_loop

.L2_next_j:
    addq    %r11, %rsi        /* row_ptr += row_stride */
    incq    %rax
    cmpq    %r12, %rax
    jb      .L2_outer

    /* ============================================================
     * Loop 3: x[i] += z[i]
     * ============================================================ */
    xorq    %rax, %rax        /* i = 0 */
    testq   %rdi, %rdi
    jz      .L3_scalar

.L3_vector:
    vmovupd (%r15,%rax,8), %ymm0      /* x[i:i+3] */
    vmovupd (%rbp,%rax,8), %ymm1      /* z[i:i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    cmpq    %rdi, %rax
    jb      .L3_vector

.L3_scalar:
    cmpq    %r12, %rax
    jae     .L3_done

.L3_scalar_loop:
    vmovsd  (%r15,%rax,8), %xmm0
    vmovsd  (%rbp,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jb      .L3_scalar_loop

.L3_done:
    /* ============================================================
     * Loop 4: w[i] += alpha * sum_j A[i][j] * x[j]
     * ============================================================ */
    movq    %r13, %rsi        /* rsi = row_ptr = A */
    xorq    %rax, %rax        /* i = 0 */

.L4_outer:
    vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = 0 (accumulator) */

    xorq    %r10, %r10        /* j = 0 */
    testq   %rdi, %rdi
    jz      .L4_scalar

.L4_vector:
    vmovupd (%rsi,%r10,8), %ymm1      /* A[i][j:j+3] */
    vmovupd (%r15,%r10,8), %ymm2      /* x[j:j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* acc += A * x */
    addq    $4, %r10
    cmpq    %rdi, %r10
    jb      .L4_vector

.L4_scalar:
    cmpq    %r12, %r10
    jae     .L4_reduce

.L4_scalar_loop:
    vmovsd  (%rsi,%r10,8), %xmm1      /* A[i][j] */
    vmovsd  (%r15,%r10,8), %xmm2      /* x[j] */
    vfmadd231sd %xmm1, %xmm2, %xmm0   /* acc[0] += A*x */
    incq    %r10
    cmpq    %r12, %r10
    jb      .L4_scalar_loop

.L4_reduce:
    /* Horizontal sum of ymm0 (4 doubles) -> xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1     /* high 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0       /* hadd within 128-bit lane -> xmm0[0] = sum */

    /* Multiply by alpha */
    vmulsd  %xmm2, %xmm0, %xmm0       /* alpha * sum */

    /* w[i] += alpha * sum */
    vmovsd  (%r14,%rax,8), %xmm1      /* w[i] */
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)

    addq    %r11, %rsi        /* row_ptr += row_stride */
    incq    %rax
    cmpq    %r12, %rax
    jb      .L4_outer

    /* ---------- Epilogue: restore callee-saved registers ---------- */
    popq    %rbp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size gemver, .-gemver
