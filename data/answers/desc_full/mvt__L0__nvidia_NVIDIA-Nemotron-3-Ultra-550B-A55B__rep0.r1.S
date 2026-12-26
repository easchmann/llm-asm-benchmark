.section .text
.globl mvt
.type mvt, @function
mvt:
    /* Save callee-saved registers */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rdx, %r13        /* r13 = x2 */
    movq    %r8,  %r14        /* r14 = y_2 */
    movq    %r9,  %r15        /* r15 = A */
    /* rsi = x1, rcx = y_1 (caller-saved, okay to clobber) */

    /* ================================================================
     * Loop 1: x1[i] += sum_j A[i*n + j] * y_1[j]
     * Vectorize inner loop (j) with step 4 (AVX2, 4 doubles per YMM)
     * Use vmulpd + vaddpd instead of FMA for compatibility.
     * ================================================================ */
    xorq    %r11, %r11                /* i = 0 */
.Loop1_outer:
    cmpq    %r11, %r12
    jge     .Loop1_done

    /* row_ptr = A + i * n * 8 */
    movq    %r11, %rax
    imulq   %r12, %rax                /* rax = i * n */
    salq    $3, %rax                  /* rax *= 8 */
    addq    %r15, %rax                /* rax = A_row */

    vxorpd  %ymm2, %ymm2, %ymm2       /* vector accumulator = 0 */
    vxorpd  %xmm4, %xmm4, %xmm4       /* scalar accumulator = 0 */

    /* Vectorized inner loop: j = 0 .. n-4 step 4 */
    xorq    %r10, %r10                /* j = 0 */
    movq    %r12, %rdx
    andq    $-4, %rdx                 /* rdx = n & ~3 (vector limit) */
.Loop1_vec:
    cmpq    %r10, %rdx
    jge     .Loop1_scalar             /* if j >= n_vec, goto scalar */

    vmovupd (%rcx,%r10,8), %ymm0      /* load y_1[j:j+4] */
    vmovupd (%rax,%r10,8), %ymm1      /* load A_row[j:j+4] */
    vmulpd  %ymm0, %ymm1, %ymm0       /* ymm0 = y1 * A */
    vaddpd  %ymm0, %ymm2, %ymm2       /* acc += ymm0 */

    addq    $4, %r10
    jmp     .Loop1_vec

/* Scalar remainder for inner loop */
.Loop1_scalar:
    cmpq    %r10, %r12
    jge     .Loop1_hsum               /* if j >= n, done */

    vmovsd  (%rcx,%r10,8), %xmm0      /* load y_1[j] */
    vmulsd  (%rax,%r10,8), %xmm0, %xmm0  /* xmm0 *= A_row[j] */
    vaddsd  %xmm0, %xmm4, %xmm4       /* scalar_acc += xmm0 */

    incq    %r10
    jmp     .Loop1_scalar

/* Horizontal sum of vector accumulator + scalar accumulator */
.Loop1_hsum:
    vhaddpd %ymm2, %ymm2, %ymm2       /* [a0+a1, a0+a1, a2+a3, a2+a3] */
    vextractf128 $1, %ymm2, %xmm3     /* xmm3 = [a2+a3, a2+a3] */
    vaddpd  %xmm3, %xmm2, %xmm2       /* xmm2 = [sum, sum] */
    vaddsd  %xmm4, %xmm2, %xmm2       /* add scalar sum */
    vaddsd  (%rsi,%r11,8), %xmm2, %xmm2 /* add x1[i] */
    vmovsd  %xmm2, (%rsi,%r11,8)      /* store x1[i] */

    incq    %r11
    jmp     .Loop1_outer

.Loop1_done:

    /* ================================================================
     * Loop 2: x2[i] += sum_j A[j*n + i] * y_2[j]
     * Vectorize outer loop (i) with step 4.
     * Inner loop (j) loads contiguous 4 doubles from row j (columns i..i+3).
     * Use vmulpd + vaddpd instead of FMA.
     * ================================================================ */
    movq    %r12, %rdi
    salq    $3, %rdi                  /* rdi = n * 8 (row stride in bytes) */

    xorq    %r11, %r11                /* i = 0 */
.Loop2_outer_vec:
    /* Check if 4 elements remain (i+3 < n) */
    leaq    4(%r11), %rdx
    cmpq    %rdx, %r12
    jl      .Loop2_outer_scalar       /* not enough for vector, goto scalar */

    /* Load x2[i:i+4] into accumulator */
    vmovupd (%r13,%r11,8), %ymm2

    /* Inner loop over j */
    xorq    %r10, %r10                /* j = 0 */
    movq    %r15, %rax                /* row_ptr = A */
.Loop2_inner_vec:
    cmpq    %r10, %r12
    jge     .Loop2_inner_vec_done

    vbroadcastsd (%r14,%r10,8), %ymm0 /* broadcast y_2[j] */
    vmovupd (%rax,%r11,8), %ymm1      /* load A[j*n + i : i+4] (contiguous) */
    vmulpd  %ymm0, %ymm1, %ymm0       /* ymm0 = y2[j] * A_chunk */
    vaddpd  %ymm0, %ymm2, %ymm2       /* acc += ymm0 */

    addq    %rdi, %rax                /* row_ptr += n*8 */
    incq    %r10
    jmp     .Loop2_inner_vec

.Loop2_inner_vec_done:
    vmovupd %ymm2, (%r13,%r11,8)      /* store x2[i:i+4] */

    addq    $4, %r11
    jmp     .Loop2_outer_vec

/* Scalar remainder for outer loop (i) */
.Loop2_outer_scalar:
    cmpq    %r11, %r12
    jge     .Loop2_done

    vxorpd  %xmm2, %xmm2, %xmm2       /* sum = 0 */
    xorq    %r10, %r10                /* j = 0 */
    movq    %r15, %rax                /* row_ptr = A */
.Loop2_scalar_inner:
    cmpq    %r10, %r12
    jge     .Loop2_scalar_inner_done

    vmovsd  (%r14,%r10,8), %xmm0      /* load y_2[j] */
    vmulsd  (%rax,%r11,8), %xmm0, %xmm0 /* xmm0 *= A[j*n+i] */
    vaddsd  %xmm0, %xmm2, %xmm2       /* sum += xmm0 */

    addq    %rdi, %rax                /* row_ptr += n*8 */
    incq    %r10
    jmp     .Loop2_scalar_inner

.Loop2_scalar_inner_done:
    vaddsd  (%r13,%r11,8), %xmm2, %xmm2 /* add x2[i] */
    vmovsd  %xmm2, (%r13,%r11,8)      /* store x2[i] */

    incq    %r11
    jmp     .Loop2_outer_scalar

.Loop2_done:

    /* Clean up YMM state for SSE compatibility */
    vzeroupper

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    retq

.size mvt, .-mvt
