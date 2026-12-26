.section .text
.balign 16
.globl gemver
.type gemver, @function

gemver:
    /* Prologue: save callee-saved registers and set up frame pointer */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment (System V AMD64 ABI):
       RDI = n, XMM0 = alpha, XMM1 = beta, RCX = A, R8 = u1, R9 = v1
       Stack arguments (relative to RBP after pushes):
         16(%rbp) = u2, 24(%rbp) = v2, 32(%rbp) = w,
         40(%rbp) = x, 48(%rbp) = y, 56(%rbp) = z
    */
    movq    %rdi, %rbx            /* n */
    movq    %rcx, %r12            /* A */
    movq    %r8,  %r13            /* u1 */
    movq    %r9,  %r14            /* v1 */

    /* Load stack arguments */
    movq    16(%rbp), %r15        /* u2 */
    movq    24(%rbp), %r9         /* v2 (caller-saved, ok to use) */
    movq    32(%rbp), %rdi        /* w */
    movq    40(%rbp), %rsi        /* x */
    movq    48(%rbp), %rdx        /* y */
    movq    56(%rbp), %rcx        /* z */

    /* Broadcast alpha and beta to YMM0, YMM1 (caller-saved) */
    vbroadcastsd %xmm0, %ymm0     /* alpha */
    vbroadcastsd %xmm1, %ymm1     /* beta */

    /* Precompute row stride in bytes: n * 8 */
    movq    %rbx, %r10
    salq    $3, %r10              /* r10 = n * 8 */

    /* Compute vector loop limit (largest multiple of 4 <= n) */
    movq    %rbx, %r8
    andq    $-4, %r8              /* r8 = limit */

    /* ================================================================
       Step 1: A = A + u1*v1^T + u2*v2^T
       Outer loop over i (rows), inner loop over j (columns) vectorized by 4.
       ================================================================ */
    movq    %r12, %r11            /* row_base = A */
    xorq    %rax, %rax            /* i = 0 */

.loop_i_step1:
    cmpq    %rbx, %rax
    jge     .end_loop_i_step1

    /* Load u1[i] and u2[i], broadcast to YMM2, YMM3 */
    vmovsd  (%r13,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovsd  (%r15,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* Inner loop over j (vectorized) */
    xorq    %rcx, %rcx            /* j = 0 */

.loop_j_step1_vec:
    cmpq    %r8, %rcx
    jge     .end_j_step1_vec

    vmovupd (%r14,%rcx,8), %ymm4      /* v1[j:j+3] */
    vmovupd (%r9,%rcx,8),  %ymm5      /* v2[j:j+3] */
    vmovupd (%r11,%rcx,8), %ymm6      /* A[i][j:j+3] */

    vmulpd  %ymm4, %ymm2, %ymm4       /* ymm4 = u1[i] * v1 */
    vmulpd  %ymm5, %ymm3, %ymm5       /* ymm5 = u2[i] * v2 */
    vaddpd  %ymm5, %ymm4, %ymm4       /* ymm4 += u2[i] * v2 */
    vaddpd  %ymm4, %ymm6, %ymm6       /* A += ... */
    vmovupd %ymm6, (%r11,%rcx,8)      /* store */

    addq    $4, %rcx
    jmp     .loop_j_step1_vec

.end_j_step1_vec:
    /* Scalar remainder for j */
    cmpq    %rbx, %rcx
    jge     .end_j_step1_scalar

.loop_j_step1_scalar:
    movsd   (%r14,%rcx,8), %xmm4      /* v1[j] */
    movsd   (%r9,%rcx,8),  %xmm5      /* v2[j] */
    movsd   (%r11,%rcx,8), %xmm6      /* A[i][j] */

    mulsd   %xmm2, %xmm4              /* u1[i] * v1[j] */
    mulsd   %xmm3, %xmm5              /* u2[i] * v2[j] */
    addsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r11,%rcx,8)

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .loop_j_step1_scalar

.end_j_step1_scalar:
    /* Next row */
    addq    %r10, %r11                /* row_base += n*8 */
    incq    %rax
    jmp     .loop_i_step1

.end_loop_i_step1:

    /* ================================================================
       Step 2: x = x + beta * A^T * y + z
       First: x += z (vectorized)
       Then: for each row j of A, x += beta * y[j] * A[j][:]
       ================================================================ */

    /* x += z */
    xorq    %r9, %r9                  /* i = 0 */

.loop_xz_vec:
    cmpq    %r8, %r9
    jge     .end_xz_vec
    vmovupd (%rsi,%r9,8), %ymm2       /* x */
    vmovupd (%rcx,%r9,8), %ymm3       /* z */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r9,8)
    addq    $4, %r9
    jmp     .loop_xz_vec

.end_xz_vec:
    cmpq    %rbx, %r9
    jge     .end_xz_scalar

.loop_xz_scalar:
    movsd   (%rsi,%r9,8), %xmm2
    addsd   (%rcx,%r9,8), %xmm2
    movsd   %xmm2, (%rsi,%r9,8)
    incq    %r9
    cmpq    %rbx, %r9
    jl      .loop_xz_scalar

.end_xz_scalar:

    /* Now compute beta * A^T * y and add to x */
    xorq    %r8, %r8                  /* j = 0 */
    movq    %r12, %r11                /* row_base = A */

.loop_j_step2:
    cmpq    %rbx, %r8
    jge     .end_loop_j_step2

    /* Load y[j], broadcast, multiply by beta -> YMM2 */
    vmovsd  (%rdx,%r8,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2       /* ymm2 = beta * y[j] */

    /* Inner loop over i (columns) */
    movq    %rbx, %rax
    andq    $-4, %rax                 /* limit_i */
    xorq    %r9, %r9                  /* i = 0 */

.loop_i_step2_vec:
    cmpq    %rax, %r9
    jge     .end_i_step2_vec

    vmovupd (%r11,%r9,8), %ymm3       /* A[j][i:i+3] */
    vmulpd  %ymm2, %ymm3, %ymm3       /* beta * y[j] * A */
    vaddpd  (%rsi,%r9,8), %ymm3, %ymm3 /* + x */
    vmovupd %ymm3, (%rsi,%r9,8)       /* store */

    addq    $4, %r9
    jmp     .loop_i_step2_vec

.end_i_step2_vec:
    cmpq    %rbx, %r9
    jge     .end_i_step2_scalar

.loop_i_step2_scalar:
    movsd   (%r11,%r9,8), %xmm3
    mulsd   %xmm2, %xmm3              /* xmm2 low = beta*y[j] */
    addsd   (%rsi,%r9,8), %xmm3
    movsd   %xmm3, (%rsi,%r9,8)
    incq    %r9
    cmpq    %rbx, %r9
    jl      .loop_i_step2_scalar

.end_i_step2_scalar:
    /* Next row */
    addq    %r10, %r11                /* row_base += n*8 */
    incq    %r8
    jmp     .loop_j_step2

.end_loop_j_step2:

    /* ================================================================
       Step 3: w = w + alpha * A * x
       For each row i: w[i] += alpha * sum_j A[i][j] * x[j]
       ================================================================ */

    xorq    %r8, %r8                  /* i = 0 */
    movq    %r12, %r11                /* row_base = A */

.loop_i_step3:
    cmpq    %rbx, %r8
    jge     .end_loop_i_step3

    /* Accumulator for dot product */
    vxorpd  %ymm2, %ymm2, %ymm2       /* zero */

    movq    %rbx, %rax
    andq    $-4, %rax                 /* limit_j */
    xorq    %r9, %r9                  /* j = 0 */

.loop_j_step3_vec:
    cmpq    %rax, %r9
    jge     .end_j_step3_vec

    vmovupd (%r11,%r9,8), %ymm3       /* A[i][j:j+3] */
    vmovupd (%rsi,%r9,8), %ymm4       /* x[j:j+3] */
    vmulpd  %ymm3, %ymm4, %ymm3       /* A * x */
    vaddpd  %ymm3, %ymm2, %ymm2       /* acc += A * x */

    addq    $4, %r9
    jmp     .loop_j_step3_vec

.end_j_step3_vec:
    /* Horizontal sum of ymm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2       /* xmm2[0] = sum of 4 elements */

    /* Scalar remainder for j */
    cmpq    %rbx, %r9
    jge     .end_j_step3_scalar

.loop_j_step3_scalar:
    movsd   (%r11,%r9,8), %xmm3
    mulsd   (%rsi,%r9,8), %xmm3
    addsd   %xmm3, %xmm2              /* accumulate into low 64 bits */
    incq    %r9
    cmpq    %rbx, %r9
    jl      .loop_j_step3_scalar

.end_j_step3_scalar:
    /* Multiply by alpha and add to w[i] */
    mulsd   %xmm0, %xmm2              /* alpha * sum (xmm0 low = alpha) */
    addsd   (%rdi,%r8,8), %xmm2       /* w[i] += ... */
    movsd   %xmm2, (%rdi,%r8,8)

    /* Next row */
    addq    %r10, %r11                /* row_base += n*8 */
    incq    %r8
    jmp     .loop_i_step3

.end_loop_i_step3:

    /* Clean up AVX state */
    vzeroupper

    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
