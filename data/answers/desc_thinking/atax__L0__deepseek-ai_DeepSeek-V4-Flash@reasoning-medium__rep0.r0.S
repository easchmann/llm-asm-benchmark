/*
 * atax: compute the product of A^T * A * x? Actually the algorithm is:
 *   y = 0
 *   for i:
 *     tmp[i] = dot(A[i,:], x)
 *     y += tmp[i] * A[i,:]
 * Which computes y = A^T * (A * x) = (A^T * A) * x.
 *
 * Parameters (System V):
 *   RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
 */
    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12      /* m */
    movq    %rsi, %r13      /* n */
    movq    %rdx, %r14      /* A */
    movq    %rcx, %r15      /* x */
    movq    %r8,  %rbx      /* y */
    movq    %r9,  %rbp      /* tmp */

    /* Zero the array y[0..n-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %r9
    shrq    $2, %r9
    je      .Lzero_y_rem
    movq    %rbx, %rdi
.Lzero_y_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %r9
    jnz     .Lzero_y_vec
.Lzero_y_rem:
    movq    %r13, %r9
    andq    $3, %r9
    je      .Lzero_y_done
.Lzero_y_scalar:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %r9
    jnz     .Lzero_y_scalar
.Lzero_y_done:

    /* Outer loop over i = 0 .. m-1 */
    movq    $0, %r8            /* i = 0 */
.Louter:
    cmpq    %r12, %r8
    jge     .Lend_outer

    /* Compute row pointer: row = A + i * n */
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r10   /* r10 = &A[i*n] */

    /* ---- 1. dot product tmp[i] = sum_j A[i*n+j] * x[j] ---- */
    vxorpd  %ymm0, %ymm0, %ymm0   /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3   /* scalar accumulator for remainder */

    movq    %r13, %r9
    shrq    $2, %r9
    je      .Ldot_rem_start
    xorq    %r11, %r11            /* j = 0 */
.Ldot_vec:
    vmovupd (%r10,%r11,8), %ymm1  /* A[i*n+j] */
    vmovupd (%r15,%r11,8), %ymm2  /* x[j] */
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %r11
    decq    %r9
    jnz     .Ldot_vec
.Ldot_rem_start:
    movq    %r13, %r9
    andq    $3, %r9
    je      .Ldot_combine
.Ldot_rem:
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  (%r15,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %r11
    decq    %r9
    jnz     .Ldot_rem
.Ldot_combine:
    /* horizontal sum of ymm0 -> xmm1 */
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1   /* xmm1[0] = sum of 4 lanes */
    vaddsd  %xmm3, %xmm1, %xmm1   /* add scalar remainder */
    vmovsd  %xmm1, (%rbp,%r8,8)   /* tmp[i] = result */

    /* ---- 2. update y[j] += A[i*n+j] * tmp[i] ---- */
    vbroadcastsd %xmm1, %ymm4     /* broadcast scalar to all lanes */

    movq    %r13, %r9
    shrq    $2, %r9
    je      .Ly_rem_start
    xorq    %r11, %r11            /* j = 0 */
.Ly_vec:
    vmovupd (%r10,%r11,8), %ymm2  /* A[i*n+j] */
    vmovupd (%rbx,%r11,8), %ymm3  /* y[j] */
    vfmadd231pd %ymm4, %ymm2, %ymm3  /* y[j] += A * scalar */
    vmovupd %ymm3, (%rbx,%r11,8)
    addq    $4, %r11
    decq    %r9
    jnz     .Ly_vec
.Ly_rem_start:
    movq    %r13, %r9
    andq    $3, %r9
    je      .Ly_done
.Ly_rem:
    vmovsd  (%r10,%r11,8), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2   /* scalar * A */
    vmovsd  (%rbx,%r11,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r11,8)
    incq    %r11
    decq    %r9
    jnz     .Ly_rem
.Ly_done:

    /* Next i */
    incq    %r8
    jmp     .Louter
.Lend_outer:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
