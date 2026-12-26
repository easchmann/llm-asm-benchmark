/*
 * Sparse Matrix-Vector Multiplication (SpMV) in CSR format.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI calling convention:
 *   RDI = nrows
 *   RSI = ncols
 *   RDX = rowptr
 *   RCX = col
 *   R8  = val
 *   R9  = x
 *   Stack[8] = y (after 6 pushes: 48 bytes offset from RSP)
 */

    .text
    .globl  spmv
    .type   spmv, @function
    .align  16
spmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved registers */
    movq    %rdi, %r12          /* r12 = nrows */
    movq    %rdx, %r13          /* r13 = rowptr */
    movq    %rcx, %r14          /* r14 = col */
    movq    %r8,  %r15          /* r15 = val */
    movq    %r9,  %rbp          /* rbp = x */
    movq    48(%rsp), %rbx      /* rbx = y */

    /* Test for zero rows */
    testq   %r12, %r12
    je      .L_done

    xorq    %rax, %rax          /* rax = row index i = 0 */

.L_outer_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r13,%rax,8), %rsi     /* rsi = rowptr[i] (start index) */
    movq    8(%r13,%rax,8), %rdi    /* rdi = rowptr[i+1] (end index) */

    /* Initialize sum for this row */
    xorpd   %xmm0, %xmm0            /* xmm0 = sum = 0.0 */

    /* Calculate iteration count (nnz) */
    subq    %rsi, %rdi              /* rdi = nnz = end - start */
    je      .L_store_result         /* If nnz == 0, skip inner loop */

    /* Compute pointer to first val element */
    leaq    (%r15,%rsi,8), %rdx     /* rdx = &val[start] */

    /* Vectorized loop: process 4 doubles (256-bit) per iteration */
    movq    %rdi, %rcx
    shrq    $2, %rcx                /* rcx = nnz / 4 (vector iterations) */
    testq   %rcx, %rcx
    je      .L_scalar_cleanup

    /* rdx = val pointer (may be unaligned, use vmovupd) */
    /* r14 = col pointer */
    /* rsi = current index */

.L_vector_loop:
    /* Load 4 vals (unaligned load safe for any address) */
    vmovupd (%rdx), %ymm1           /* val[i..i+3] */

    /* Load 4 column indices */
    movq    (%r14,%rsi,8), %r8      /* col[i] */
    movq    8(%r14,%rsi,8), %r9     /* col[i+1] */
    movq    16(%r14,%rsi,8), %r10   /* col[i+2] */
    movq    24(%r14,%rsi,8), %r11   /* col[i+3] */

    /* Gather 4 x values via scalar loads */
    vmovsd  (%rbp,%r8,8), %xmm2     /* x[col[i]]   */
    vmovsd  (%rbp,%r9,8), %xmm3     /* x[col[i+1]] */
    vmovsd  (%rbp,%r10,8), %xmm4    /* x[col[i+2]] */
    vmovsd  (%rbp,%r11,8), %xmm5    /* x[col[i+3]] */

    /* Pack x values into ymm2: [x0, x1, x2, x3] */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2  /* ymm2 = [x0, x1] */
    vinsertf128 $1, %xmm5, %ymm4, %ymm4  /* ymm4 = [x2, x3] */
    vperm2f128  $0x20, %ymm4, %ymm2, %ymm2  /* ymm2 = [x0, x1, x2, x3] */

    /* Multiply and accumulate */
    vmulpd    %ymm2, %ymm1, %ymm1           /* val * x */
    vaddpd    %ymm1, %ymm0, %ymm0           /* sum += ... (ymm0 holds 4 partial sums) */

    /* Advance pointers */
    addq    $32, %rdx                       /* val += 4 */
    addq    $4, %rsi                        /* index += 4 */
    decq    %rcx
    jne     .L_vector_loop

    /* Horizontal sum of ymm0 (4 partial sums) -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1           /* High 128 bits */
    vaddpd    %xmm1, %xmm0, %xmm0           /* Add high to low -> [s0+s2, s1+s3] */
    vhaddpd   %xmm0, %xmm0, %xmm0           /* Horizontal add -> [total, total] */

.L_scalar_cleanup:
    /* Handle remaining 1, 2, or 3 elements */
    andq    $3, %rdi                        /* rdi = nnz % 4 */
    je      .L_store_result

.L_scalar_loop:
    vmovsd  (%rdx), %xmm1
    movq    (%r14,%rsi,8), %rcx
    vmovsd  (%rbp,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    incq    %rsi
    decq    %rdi
    jne     .L_scalar_loop

.L_store_result:
    /* Store sum to y[i] */
    vmovsd  %xmm0, (%rbx,%rax,8)

    /* Next row */
    incq    %rax
    cmpq    %r12, %rax
    jne     .L_outer_loop

.L_done:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
