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

    /* ---------- Argument register mapping (System V AMD64) ---------- */
    /* Integer/pointer args in registers */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = A (base) */
    /* rdx = u1, rcx = v1, r8 = u2, r9 = v2 - keep in place for Loop 1 */

    /* Floating-point args: preserve alpha in xmm2, beta in xmm3 */
    vmovapd %xmm0, %xmm2      /* xmm2 = alpha */
    vmovapd %xmm1, %xmm3      /* xmm3 = beta  */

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
    vmovupd (%rcx,%r10,8), %ymm4      /* v1 */
    vmovupd (%r9,%r10,8), %ymm5       /* v2 */

    /* ymm6 = u1[i]*v1 + u2[i]*v2 */
    vmulpd  %ymm4, %ymm0, %ymm6       /* ymm6 = u1[i] * v1 */
    vfmadd132pd %ymm1, %ymm5, %ymm6   /* ymm6 += u2[i] * v2 */

    /* Load A[i][j:j+3], add, store */
    vmovupd (%rsi,%r10,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rsi,%r10,8)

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
    vmulsd  %xmm4, %xmm0, %xmm6       /* u1[i] * v1[j] */
    vfmadd132sd %xmm1, %xmm5, %xmm6   /* += u2[i] * v2[j] */
    vmovsd  (%rsi,%r10,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rsi,%r10,8)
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
    vmovupd (%rsi,%r10,8), %ymm4      /* A row j, columns i..i+3 */
    vmovupd (%r15,%r10,8), %ymm5      /* x[i:i+3] */

    /* x += beta*y[j]*A */
    vfmadd132pd %ymm0, %ymm4, %ymm5   /* ymm5 += ymm0 * ymm4 */
    vmovupd %ymm5, (%r15,%r10,8)      /* store x */

    addq    $4, %r10
    cmpq    %rdi, %r10
    jb      .L2_vector

.L2_scalar:
    cmpq    %r12, %r10
    jae     .L2_next_j

.L2_scalar_loop:
    vmovsd  (%rsi,%r10,8), %xmm4      /* A[j][i] */
    vmovsd  (%r15,%r10,8), %xmm5      /* x[i] */
    vfmadd132sd %xmm0, %xmm4, %xmm5   /* x[i] += beta*y[j]*A[j][i] */
    vmovsd  %xmm5, (%r15,%r10,8)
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
    vmovupd (%r15,%rax,8), %ymm4      /* x[i:i+3] */
    vmovupd (%rbp,%rax,8), %ymm5      /* z[i:i+3] */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rax,8)
    addq    $4, %rax
    cmpq    %rdi, %rax
    jb      .L3_vector

.L3_scalar:
    cmpq    %r12, %rax
    jae     .L3_done

.L3_scalar_loop:
    vmovsd  (%r15,%rax,8), %xmm4
    vmovsd  (%rbp,%rax,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rax,8)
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
    vxorpd  %ymm4, %ymm4, %ymm4       /* ymm4 = 0 (vector accumulator) */
    vxorpd  %xmm7, %xmm7, %xmm7       /* xmm7 = 0 (scalar accumulator) */

    xorq    %r10, %r10        /* j = 0 */
    testq   %rdi, %rdi
    jz      .L4_scalar

.L4_vector:
    vmovupd (%rsi,%r10,8), %ymm5      /* A[i][j:j+3] */
    vmovupd (%r15,%r10,8), %ymm6      /* x[j:j+3] */
    vfmadd132pd %ymm5, %ymm6, %ymm4   /* acc += A * x */
    addq    $4, %r10
    cmpq    %rdi, %r10
    jb      .L4_vector

.L4_scalar:
    cmpq    %r12, %r10
    jae     .L4_reduce

.L4_scalar_loop:
    vmovsd  (%rsi,%r10,8), %xmm5      /* A[i][j] */
    vmovsd  (%r15,%r10,8), %xmm6      /* x[j] */
    vfmadd132sd %xmm5, %xmm6, %xmm7   /* scalar_acc += A*x */
    incq    %r10
    cmpq    %r12, %r10
    jb      .L4_scalar_loop

.L4_reduce:
    /* Horizontal sum of ymm4 (4 doubles) -> xmm4[0] */
    vextractf128 $1, %ymm4, %xmm5     /* high 128 bits -> xmm5 */
    vaddpd  %xmm5, %xmm4, %xmm4       /* add high to low */
    vhaddpd %xmm4, %xmm4, %xmm4       /* hadd within 128-bit lane -> xmm4[0] = sum */

    /* Add scalar remainder */
    vaddsd  %xmm7, %xmm4, %xmm4

    /* Multiply by alpha (xmm2) */
    vmulsd  %xmm2, %xmm4, %xmm4       /* alpha * sum */

    /* w[i] += alpha * sum */
    vmovsd  (%r14,%rax,8), %xmm7      /* w[i] */
    vaddsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, (%r14,%rax,8)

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
