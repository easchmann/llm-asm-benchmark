/* mvt.S - Matrix-Vector Transpose multiplication
 * Computes:
 *   x1[i] += sum_j A[i*n + j] * y_1[j]   for i=0..n-1
 *   x2[i] += sum_j A[j*n + i] * y_2[j]   for i=0..n-1
 * Uses AVX2/FMA instructions.
 */
.section .text
.align 16
.globl mvt
.type mvt, @function
mvt:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = x1 */
    movq    %rdx, %r14        /* r14 = x2 */
    movq    %rcx, %r15        /* r15 = y_1 */
    movq    %r8,  %rbx        /* rbx = y_2 */
    movq    %r9,  %rbp        /* rbp = A */

    /* ========== Loop 1: x1 += A * y_1 (row-wise) ========== */
    xorq    %rdi, %rdi        /* i = 0 */
.Loop1_outer:
    cmpq    %rdi, %r12
    jge     .Loop1_done

    /* Initialize vector and scalar accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3   /* xmm3 = scalar accumulator */

    /* Compute base address of row i: A + i*n*8 */
    movq    %rdi, %rax
    imulq   %r12, %rax            /* rax = i * n */
    shlq    $3, %rax              /* rax = i * n * 8 (bytes) */
    leaq    (%rbp,%rax), %rdx     /* rdx = row_base */

    /* Vectorized inner loop (j step 4) */
    movq    %r12, %rcx
    shrq    $2, %rcx              /* rcx = n / 4 */
    xorq    %rsi, %rsi            /* j = 0 */
    testq   %rcx, %rcx
    jz      .Loop1_vec_done
.Loop1_vec:
    vmovupd (%rdx,%rsi,8), %ymm1      /* load A[i][j..j+3] */
    vmovupd (%r15,%rsi,8), %ymm2      /* load y_1[j..j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* ymm0 += ymm1 * ymm2 */
    addq    $4, %rsi                  /* advance by 4 elements */
    decq    %rcx
    jnz     .Loop1_vec
.Loop1_vec_done:

    /* Scalar remainder loop (0-3 elements) */
    movq    %r12, %rcx
    andq    $3, %rcx                /* rcx = n % 4 */
    testq   %rcx, %rcx
    jz      .Loop1_scalar_done
.Loop1_scalar:
    vmovsd  (%rdx,%rsi,8), %xmm1      /* load A[i][j] */
    vmovsd  (%r15,%rsi,8), %xmm2      /* load y_1[j] */
    vfmadd231sd %xmm1, %xmm2, %xmm3   /* xmm3 += xmm1 * xmm2 */
    addq    $8, %rsi                  /* advance by 1 element (8 bytes) */
    decq    %rcx
    jnz     .Loop1_scalar
.Loop1_scalar_done:

    /* Horizontal sum of ymm0 (4 elements) */
    vextractf128 $1, %ymm0, %xmm4     /* high 128 bits */
    vaddpd  %xmm4, %xmm0, %xmm0       /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0       /* horizontal add: xmm0[0] = sum of 4 elements */

    /* Add scalar remainder */
    vaddsd  %xmm3, %xmm0, %xmm0

    /* Add to x1[i] and store */
    vaddsd  (%r13,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rdi,8)

    incq    %rdi
    jmp     .Loop1_outer
.Loop1_done:

    /* ========== Loop 2: x2 += A^T * y_2 (column-wise via row updates) ========== */
    xorq    %rdi, %rdi        /* j = 0 */
.Loop2_outer:
    cmpq    %rdi, %r12
    jge     .Loop2_done

    /* Load y_2[j] and broadcast to all lanes */
    vmovsd  (%rbx,%rdi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* Compute base address of row j: A + j*n*8 */
    movq    %rdi, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax), %rdx     /* rdx = row_base for row j */

    /* Vectorized inner loop (i step 4) */
    movq    %r12, %rcx
    shrq    $2, %rcx              /* rcx = n / 4 */
    xorq    %rsi, %rsi            /* i = 0 */
    testq   %rcx, %rcx
    jz      .Loop2_vec_done
.Loop2_vec:
    vmovupd (%r14,%rsi,8), %ymm0      /* load x2[i..i+3] */
    vmovupd (%rdx,%rsi,8), %ymm1      /* load A[j][i..i+3] */
    vfmadd231pd %ymm1, %ymm4, %ymm0   /* ymm0 += ymm1 * ymm4 */
    vmovupd %ymm0, (%r14,%rsi,8)      /* store x2[i..i+3] */
    addq    $4, %rsi                  /* advance by 4 elements */
    decq    %rcx
    jnz     .Loop2_vec
.Loop2_vec_done:

    /* Scalar remainder loop (0-3 elements) */
    movq    %r12, %rcx
    andq    $3, %rcx                /* rcx = n % 4 */
    testq   %rcx, %rcx
    jz      .Loop2_scalar_done
.Loop2_scalar:
    vmovsd  (%r14,%rsi,8), %xmm0      /* load x2[i] */
    vmovsd  (%rdx,%rsi,8), %xmm1      /* load A[j][i] */
    vfmadd231sd %xmm1, %xmm4, %xmm0   /* xmm0 += xmm1 * xmm4 */
    vmovsd  %xmm0, (%r14,%rsi,8)      /* store x2[i] */
    addq    $8, %rsi                  /* advance by 1 element (8 bytes) */
    decq    %rcx
    jnz     .Loop2_scalar
.Loop2_scalar_done:

    incq    %rdi
    jmp     .Loop2_outer
.Loop2_done:

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
