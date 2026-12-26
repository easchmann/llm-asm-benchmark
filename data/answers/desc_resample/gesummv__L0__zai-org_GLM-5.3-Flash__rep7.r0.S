/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   n     -> rdi       alpha -> xmm0     beta  -> xmm1
 *   A     -> rsi       B     -> rdx      tmp   -> rcx
 *   x     -> r8        y     -> r9
 *
 * For each row i (processed with AVX, 4 doubles per iteration):
 *   tmp[i] = sum_j A[i*n+j]*x[j]
 *   y[i]   = alpha*tmp[i] + beta*sum_j B[i*n+j]*x[j]
 *
 * Tail elements (n % 4) are handled with scalar SSE2-style ops.
 */
    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rax                       /* dummy push, keeps stack tidy */

    /* Save integer arguments / set up persistent pointers */
    mov  %rdi, %rbx                 /* n */
    shl  $3, %rbx                   /* row stride in bytes: n*8 */
    mov  %rdi, %r12                 /* n (for loop trip counts) */
    mov  %rsi, %r10                 /* A row pointer */
    mov  %rdx, %r11                 /* B row pointer */
    mov  %rcx, %r13                 /* tmp pointer */
    mov  %r8,  %r14                 /* x pointer */
    mov  %r9,  %r15                 /* y pointer */
    /* rdi = remaining row counter (still n) */

.Lrow_loop:
    /* zero accumulators for this row */
    vxorpd %ymm2, %ymm2, %ymm2      /* vector accA */
    vxorpd %ymm3, %ymm3, %ymm3      /* vector accB */
    vxorpd %xmm6, %xmm6, %xmm6      /* scalar accA (tail) */
    vxorpd %xmm7, %xmm7, %xmm7      /* scalar accB (tail) */

    /* inner-loop pointers for this row */
    mov  %r10, %rdx                 /* A + i*n */
    mov  %r11, %rcx                 /* B + i*n */
    mov  %r14, %r8                  /* x */

    /* vectorized part: number of bytes covered by full 4-wide chunks */
    mov  %r12, %rax
    and  $-4, %rax                  /* floor(n/4)*4 elements */
    shl  $3, %rax                   /* in bytes */

.Lvec_loop:
    vmovupd (%r8),  %ymm4           /* x[j..j+3] */
    vmulpd  (%rdx), %ymm4, %ymm5    /* A[i*n+j..+3] * x[j..j+3] */
    vmulpd  (%rcx), %ymm4, %ymm6    /* B[i*n+j..+3] * x[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2     /* accA += */
    vaddpd  %ymm6, %ymm3, %ymm3     /* accB += */
    add     $32, %rdx
    add     $32, %rcx
    add     $32, %r8
    sub     $32, %rax
    jnz     .Lvec_loop

    /* scalar tail: n % 4 remaining elements */
    mov  %r12, %r9
    and  $3, %r9
    jz   .Lhadd
.Ltail_loop:
    vmovsd (%r8),  %xmm4            /* x[j] */
    vmulsd (%rdx), %xmm4, %xmm5     /* A[i*n+j] * x[j] */
    vaddsd %xmm5, %xmm6, %xmm6      /* accA += */
    vmulsd (%rcx), %xmm4, %xmm5     /* B[i*n+j] * x[j] */
    vaddsd %xmm5, %xmm7, %xmm7      /* accB += */
    add    $8, %rdx
    add    $8, %rcx
    add    $8, %r8
    dec    %r9
    jnz    .Ltail_loop

.Lhadd:
    /* horizontal reduction of the 4-lane vector accumulators */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd   %xmm4, %xmm2, %xmm2
    vhaddpd  %xmm2, %xmm2, %xmm2    /* low lane = sum of accA lanes */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd   %xmm4, %xmm3, %xmm3
    vhaddpd  %xmm3, %xmm3, %xmm3    /* low lane = sum of accB lanes */

    /* fold in the scalar-tail accumulators */
    vaddsd  %xmm6, %xmm2, %xmm2     /* tmp_sum = full A row sum */
    vaddsd  %xmm7, %xmm3, %xmm3     /* y_sum   = full B row sum */

    /* final combine: y[i] = alpha*tmp_sum + beta*y_sum */
    vmulsd  %xmm2, %xmm0, %xmm4     /* alpha * tmp_sum */
    vmulsd  %xmm3, %xmm1, %xmm5     /* beta * y_sum */
    vaddsd  %xmm5, %xmm4, %xmm4

    /* store results for this row */
    vmovsd  %xmm2, (%r13)           /* tmp[i] */
    vmovsd  %xmm4, (%r15)           /* y[i]   */

    /* advance row pointers */
    add  %rbx, %r10
    add  %rbx, %r11
    add  $8, %r13
    add  $8, %r15
    dec  %rdi
    jnz  .Lrow_loop

    pop  %rax
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size gesummv, .-gesummv
