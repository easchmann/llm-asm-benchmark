/*
 * gemver implementation in x86-64 assembly (AT&T syntax, GNU assembler)
 * Computes:
 *   A  += u1 * v1^T + u2 * v2^T
 *   x  += beta * A^T * y + z
 *   w  += alpha * A * x
 *
 * System V AMD64 ABI calling convention:
 *   RDI  = n (long)
 *   XMM0 = alpha (double)
 *   XMM1 = beta  (double)
 *   RSI  = A (double*)
 *   RDX  = u1 (const double*)
 *   RCX  = v1 (const double*)
 *   R8   = u2 (const double*)
 *   R9   = v2 (const double*)
 *   Stack (relative to RSP on entry):
 *     [RSP+8]  = w (double*)
 *     [RSP+16] = x (double*)
 *     [RSP+24] = y (const double*)
 *     [RSP+32] = z (const double*)
 */

.section .text
.balign 32
.globl gemver
.type gemver, @function
gemver:
    /* ----- Prologue: save callee-saved regs ----- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ----- Argument shuffle into preserved registers ----- */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = A */
    movq    %rdx, %r14        /* r14 = u1 */
    movq    %rcx, %r15        /* r15 = v1 */
    movq    %r8,  %rbx        /* rbx = u2 */
    movq    %r9,  %rbp        /* rbp = v2 */

    movq    8(%rsp),  %rdi    /* rdi = w (will be used in step 3) */
    movq    16(%rsp), %rsi    /* rsi = x */
    movq    24(%rsp), %rdx    /* rdx = y */
    movq    32(%rsp), %rcx    /* rcx = z */

    /* alpha in XMM0, beta in XMM1 are kept there throughout */

    /* ============================================================
     * Step 1: A += outer(u1, v1) + outer(u2, v2)
     * A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
     * Loop i outer, j inner vectorized (4 doubles per iter with AVX2).
     * ============================================================ */
    xorq    %rax, %rax                /* i = 0 */
.L_step1_i:
    cmpq    %r12, %rax
    jge     .L_step1_i_done

    /* Load u1[i], u2[i] and broadcast to YMM */
    vmovsd  (%r14,%rax,8), %xmm2      /* u1[i] */
    vmovsd  (%rbx,%rax,8), %xmm3      /* u2[i] */
    vbroadcastsd %xmm2, %ymm4         /* ymm4 = u1[i] * 4 */
    vbroadcastsd %xmm3, %ymm5         /* ymm5 = u2[i] * 4 */

    /* Row pointer: A + i*n */
    movq    %rax, %r8
    imulq   %r12, %r8                 /* r8 = i * n */
    leaq    (%r13,%r8,8), %r8         /* r8 = &A[i*n] */

    movq    %r15, %r9                 /* r9 = v1 base */
    movq    %rbp, %r10                /* r10 = v2 base */

    xorq    %r11, %r11                /* j = 0 */
.L_step1_j:
    cmpq    %r12, %r11
    jge     .L_step1_j_done

    leaq    4(%r11), %rax
    cmpq    %r12, %rax
    jg      .L_step1_j_scalar

    /* Vector body: 4 doubles */
    vmovupd (%r9,%r11,8), %ymm0       /* v1[j..j+3] */
    vmovupd (%r10,%r11,8), %ymm1      /* v2[j..j+3] */

    vmulpd  %ymm4, %ymm0, %ymm0       /* u1[i] * v1 */
    vmulpd  %ymm5, %ymm1, %ymm1       /* u2[i] * v2 */
    vaddpd  %ymm1, %ymm0, %ymm0       /* sum of outer products */

    vmovupd (%r8,%r11,8), %ymm1       /* load A row segment */
    vaddpd  %ymm0, %ymm1, %ymm1       /* accumulate */
    vmovupd %ymm1, (%r8,%r11,8)       /* store back */

    addq    $4, %r11
    jmp     .L_step1_j

.L_step1_j_scalar:
    /* Scalar remainder */
    vmovsd  (%r9,%r11,8), %xmm0       /* v1[j] */
    vmulsd  %xmm2, %xmm0, %xmm0       /* u1[i]*v1[j] */
    vmovsd  (%r10,%r11,8), %xmm1      /* v2[j] */
    vmulsd  %xmm3, %xmm1, %xmm1       /* u2[i]*v2[j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%r8,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r11,8)
    incq    %r11
    jmp     .L_step1_j

.L_step1_j_done:
    incq    %rax
    jmp     .L_step1_i

.L_step1_i_done:

    /* ============================================================
     * Step 2: x += beta * A^T * y + z
     * x[j] += beta * sum_i (A[i*n+j] * y[i]) + z[j]
     * Process j in chunks of 4, inner loop over i (scalar strided loads).
     * ============================================================ */
    movq    %r12, %r8         /* r8 = n */
    movq    %r13, %r9         /* r9 = A base */
    movq    %rdx, %r10        /* r10 = y base */
    movq    %rsi, %r11        /* r11 = x base */
    movq    %rcx, %r15        /* r15 = z base */

    xorq    %rax, %rax                /* j = 0 */
.L_step2_j:
    cmpq    %r8, %rax
    jge     .L_step2_done

    leaq    4(%rax), %rdx
    cmpq    %r8, %rdx
    jg      .L_step2_j_scalar

    /* Load 4 x and 4 z values into XMM pairs */
    vmovapd (%r11,%rax,8), %xmm2      /* x[j], x[j+1] */
    vmovapd 16(%r11,%rax,8), %xmm3    /* x[j+2], x[j+3] */
    vmovapd (%r15,%rax,8), %xmm4      /* z[j], z[j+1] */
    vmovapd 16(%r15,%rax,8), %xmm5    /* z[j+2], z[j+3] */

    vaddpd  %xmm4, %xmm2, %xmm2       /* acc0 = x + z */
    vaddpd  %xmm5, %xmm3, %xmm3       /* acc1 = x + z */

    xorq    %rdx, %rdx                /* i = 0 */
.L_step2_i:
    cmpq    %r8, %rdx
    jge     .L_step2_i_done

    /* Load y[i] and broadcast to both lanes of an XMM */
    vmovsd  (%r10,%rdx,8), %xmm0
    vmovsd  %xmm0, %xmm6
    vshufpd $0, %xmm0, %xmm0, %xmm0   /* [y[i], y[i]] */

    /* Row pointer A + i*n */
    movq    %rdx, %r14
    imulq   %r8, %r14
    leaq    (%r9,%r14,8), %r14

    /* Load 4 A elements (two pairs) */
    vmovapd (%r14,%rax,8), %xmm4      /* A[i*n+j], A[i*n+j+1] */
    vmovapd 16(%r14,%rax,8), %xmm5    /* A[i*n+j+2], A[i*n+j+3] */

    /* Multiply by y[i] */
    vmulpd  %xmm0, %xmm4, %xmm4
    vmulpd  %xmm0, %xmm5, %xmm5

    /* Scale by beta (broadcast beta) */
    vmovsd  %xmm1, %xmm7
    vshufpd $0, %xmm1, %xmm1, %xmm1   /* [beta, beta] */
    vmulpd  %xmm1, %xmm4, %xmm4
    vmulpd  %xmm1, %xmm5, %xmm5

    /* Accumulate */
    vaddpd  %xmm4, %xmm2, %xmm2
    vaddpd  %xmm5, %xmm3, %xmm3

    incq    %rdx
    jmp     .L_step2_i

.L_step2_i_done:
    /* Store results */
    vmovapd %xmm2, (%r11,%rax,8)
    vmovapd %xmm3, 16(%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_step2_j

.L_step2_j_scalar:
    /* Scalar version for 1 element */
    vmovsd  (%r11,%rax,8), %xmm2      /* x[j] */
    vaddsd  (%r15,%rax,8), %xmm2, %xmm2  /* + z[j] */

    xorq    %rdx, %rdx
.L_step2_i_scalar:
    cmpq    %r8, %rdx
    jge     .L_step2_i_scalar_done

    vmovsd  (%r10,%rdx,8), %xmm0      /* y[i] */
    movq    %rdx, %r14
    imulq   %r8, %r14
    leaq    (%r9,%r14,8), %r14
    vmulsd  (%r14,%rax,8), %xmm0, %xmm0  /* A[i*n+j] * y[i] */
    vmulsd  %xmm1, %xmm0, %xmm0          /* * beta */
    vaddsd  %xmm0, %xmm2, %xmm2

    incq    %rdx
    jmp     .L_step2_i_scalar

.L_step2_i_scalar_done:
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .L_step2_j

.L_step2_done:

    /* ============================================================
     * Step 3: w += alpha * A * x
     * w[i] += alpha * sum_j (A[i*n+j] * x[j])
     * Loop i outer, j inner vectorized (contiguous access).
     * ============================================================ */
    movq    8(%rsp), %rdi     /* rdi = w base (reload) */
    movq    %r11, %rsi        /* rsi = x base (saved in r11) */
    /* alpha in XMM0, n in r12, A in r13 */

    xorq    %rax, %rax                /* i = 0 */
.L_step3_i:
    cmpq    %r12, %rax
    jge     .L_step3_done

    /* Load current w[i] */
    vmovsd  (%rdi,%rax,8), %xmm2

    /* Row pointer A + i*n */
    movq    %rax, %r8
    imulq   %r12, %r8
    leaq    (%r13,%r8,8), %r8

    /* Vector accumulator for dot product (4 lanes) */
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rdx, %rdx                /* j = 0 */
.L_step3_j:
    cmpq    %r12, %rdx
    jge     .L_step3_j_done

    leaq    4(%rdx), %r9
    cmpq    %r12, %r9
    jg      .L_step3_j_scalar

    vmovupd (%rsi,%rdx,8), %ymm0      /* x[j..j+3] */
    vmovupd (%r8,%rdx,8), %ymm1       /* A[i*n+j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    addq    $4, %rdx
    jmp     .L_step3_j

.L_step3_j_scalar:
    vmovsd  (%rsi,%rdx,8), %xmm0
    vmulsd  (%r8,%rdx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3       /* accumulate into low lane of ymm3 */
    incq    %rdx
    jmp     .L_step3_j

.L_step3_j_done:
    /* Horizontal sum of ymm3 -> xmm3 low qword */
    vextractf128 $1, %ymm3, %xmm4     /* high 128 bits */
    vaddpd  %xmm4, %xmm3, %xmm3       /* add high to low */
    vhaddpd %xmm3, %xmm3, %xmm3       /* horizontal add within low 128 */
    /* result in low 64 bits of xmm3 */

    /* Scale by alpha and add w[i] */
    vmulsd  %xmm0, %xmm3, %xmm3       /* alpha * sum */
    vaddsd  %xmm2, %xmm3, %xmm3       /* + w[i] */

    /* Store back */
    vmovsd  %xmm3, (%rdi,%rax,8)

    incq    %rax
    jmp     .L_step3_i

.L_step3_done:

    /* ----- Epilogue ----- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
