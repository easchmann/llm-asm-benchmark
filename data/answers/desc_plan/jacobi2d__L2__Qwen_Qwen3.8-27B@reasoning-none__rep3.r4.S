/*
 * jacobi2d - 5-point Jacobi stencil implementation using AVX2
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V x86-64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * A and B are n x n matrices, row-major.
 * Interior points: 1 <= i, j <= n-2
 *
 * Each step:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 */

    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* Constant 0.2 as a double */
    .section .rodata
    .align 8
.Lconst_0_2:
    .double 0.2

    .section .text
    .align 16

jacobi2d:
    /*
     * Register allocation:
     * Callee-saved registers used:
     * rbx  = A base
     * r12  = B base
     * r13  = tsteps (step counter)
     * r14  = n
     * r15  = stride = n * 8
     *
     * Caller-saved / local:
     * r8   = i (row index)
     * r9   = num_full_vecs = (n-2)/8
     * r10  = remainder = (n-2)%8
     * r11  = temporary / column index in scalar tail
     * rax  = scratch
     */

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments */
    movq    %rdi, %r13         /* r13 = tsteps */
    movq    %rsi, %r14         /* r14 = n */
    movq    %rdx, %rbx         /* rbx = A base */
    movq    %rcx, %r12         /* r12 = B base */

    /* Compute stride = n * 8 bytes */
    movq    %r14, %r15
    shlq    $3, %r15                 /* r15 = n * 8 */

    /* Interior count = n - 2 */
    movq    %r14, %rax
    subq    $2, %rax                 /* rax = n - 2 */

    /* num_full_vecs = (n-2) / 8 */
    movq    %rax, %r9
    shrq    $3, %r9                  /* r9 = (n-2) / 8 */

    /* remainder = (n-2) % 8 */
    movq    %rax, %r10
    andq    $7, %r10                 /* r10 = (n-2) % 8 */

    /* Load 0.2 constant into ymm0 */
    vmovapd .Lconst_0_2, %ymm0

    /* If tsteps <= 0, just return (though guaranteed >= 1) */
    cmpq    $0, %r13
    jle     .Ldone

.Lstep_loop:
    /* For each row i from 1 to n-2 */
    movq    $1, %r8                  /* r8 = i = 1 */

.Lrow_loop:
    /*
     * Compute row pointers for row i (r8):
     * A row i:    A + i * stride
     * A row i-1:  A + (i-1) * stride
     * A row i+1:  A + (i+1) * stride
     * B row i:    B + i * stride
     * B row i-1:  B + (i-1) * stride
     * B row i+1:  B + (i+1) * stride
     */

    /* A row i: offset = i * stride */
    movq    %r8, %rax
    imulq   %r15, %rax               /* rax = i * stride */
    leaq    (%rbx, %rax), %r11       /* r11 = A + i*stride */

    /* B row i */
    leaq    (%r12, %rax), %rdx       /* rdx = B + i*stride */

    /* A row i-1: offset = (i-1) * stride */
    leaq    -1(%r8), %rax
    imulq   %r15, %rax               /* rax = (i-1) * stride */
    leaq    (%rbx, %rax), %rcx       /* rcx = A + (i-1)*stride */

    /* B row i-1 */
    leaq    (%r12, %rax), %rsi       /* rsi = B + (i-1)*stride */

    /* A row i+1: offset = (i+1) * stride */
    leaq    1(%r8), %rax
    imulq   %r15, %rax               /* rax = (i+1) * stride */
    leaq    (%rbx, %rax), %rdi       /* rdi = A + (i+1)*stride */

    /* B row i+1 */
    leaq    (%r12, %rax), %rbp       /* rbp = B + (i+1)*stride */

    /*
     * Now:
     *   r11  = A + i*stride       (A current row)
     *   rdx  = B + i*stride       (B current row)
     *   rcx  = A + (i-1)*stride   (A row above)
     *   rsi  = B + (i-1)*stride   (B row above)
     *   rdi  = A + (i+1)*stride   (A row below)
     *   rbp  = B + (i+1)*stride   (B row below)
     *   r8   = i (preserved)
     */

    /* Check if we have any full vectors */
    cmpq    $0, %r9
    je      .Lscalar_tail            /* skip if no full vectors */

    /* Vector loop: chunk index k from 0 to r9-1 */
    movq    $0, %rax                 /* rax = chunk counter k */

.Lvec_chunk:
    /* Compute byte offset for chunk k: k * 64 */
    /* k * 8 */
    leaq    (%rax, %rax, 7), %r11    /* r11 = k * 8 */
    /* k * 64 */
    leaq    (%r11, %r11, 7), %r11    /* r11 = k * 64 */

    /*
     * For chunk starting at column j0 = 1 + 8*k:
     *   Center offset from row base = j0 * 8 = (1 + 8k) * 8 = 8 + 64k
     *   Left offset  = 8 + 64k - 8 = 64k
     *   Right offset = 8 + 64k + 8 = 16 + 64k
     *
     * So for a given row pointer base_ptr:
     *   Left:   base_ptr + r11
     *   Center: base_ptr + r11 + 8
     *   Right:  base_ptr + r11 + 16
     */

    /* Load 5 values for B-from-A: */
    /* A[i][j-1..j+6]   : r11 + r11 */
    vmovapd (%r11, %r11), %ymm1
    /* A[i][j..j+7]     : r11 + r11 + 8 */
    vmovapd 8(%r11, %r11), %ymm2
    /* A[i][j+1..j+8]   : r11 + r11 + 16 */
    vmovapd 16(%r11, %r11), %ymm3
    /* A[i-1][j..j+7]   : rcx + r11 + 8 */
    vmovapd 8(%rcx, %r11), %ymm4
    /* A[i+1][j..j+7]   : rdi + r11 + 8 */
    vmovapd 8(%rdi, %r11), %ymm5

    /* Sum: ymm1 + ymm2 + ymm3 + ymm4 + ymm5 */
    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm7

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm7, %ymm7

    /* Store to B[i][j..j+7]: rdx + r11 + 8 */
    vmovapd %ymm7, 8(%rdx, %r11)

    /* Now compute A from B for this chunk */
    /* B[i][j-1..j+6]   : rdx + r11 */
    vmovapd (%rdx, %r11), %ymm1
    /* B[i][j..j+7]     : rdx + r11 + 8 */
    vmovapd 8(%rdx, %r11), %ymm2
    /* B[i][j+1..j+8]   : rdx + r11 + 16 */
    vmovapd 16(%rdx, %r11), %ymm3
    /* B[i-1][j..j+7]   : rsi + r11 + 8 */
    vmovapd 8(%rsi, %r11), %ymm4
    /* B[i+1][j..j+7]   : rbp + r11 + 8 */
    vmovapd 8(%rbp, %r11), %ymm5

    /* Sum */
    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm7

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm7, %ymm7

    /* Store to A[i][j..j+7]: r11 + r11 + 8 */
    vmovapd %ymm7, 8(%r11, %r11)

    /* Next chunk */
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lvec_chunk

.Lscalar_tail:
    /*
     * Scalar tail: process remaining r10 elements
     * Starting column: 1 + 8 * r9
     * For each j from (1 + 8*r9) to (n-2):
     */

    /* Compute starting j for scalar tail: 1 + 8*r9 */
    leaq    (%r9, %r9, 7), %rax      /* r9 * 8 */
    leaq    1(%rax), %rax            /* rax = 1 + 8*r9 = starting j */

    /* End j = n-2 */
    leaq    -2(%r14), %r11           /* r11 = n-2 */

    /* Compare start_j with end_j */
    cmpq    %r11, %rax
    jg      .Lnext_row               /* if start_j > end_j, no scalar work */

    /* rax = current j */

.Lscalar_loop:
    /* rax = current j */
    /* Compute byte offset: j * 8 */
    leaq    (%rax, %rax, 7), %r11    /* r11 = j * 8 */

    /* Compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) */
    vmovsd  (%r11, %r11), %xmm1      /* A[i][j] */
    vmovsd  -8(%r11, %r11), %xmm2    /* A[i][j-1] */
    vmovsd  8(%r11, %r11), %xmm3     /* A[i][j+1] */
    vmovsd  8(%rcx, %r11), %xmm4     /* A[i-1][j] */
    vmovsd  8(%rdi, %r11), %xmm5     /* A[i+1][j] */

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  .Lconst_0_2, %xmm1, %xmm1

    vmovsd  %xmm1, 8(%rdx, %r11)     /* B[i][j] */

    /* Compute A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) */
    vmovsd  8(%rdx, %r11), %xmm1     /* B[i][j] */
    vmovsd  (%rdx, %r11), %xmm2      /* B[i][j-1] */
    vmovsd  16(%rdx, %r11), %xmm3    /* B[i][j+1] */
    vmovsd  8(%rsi, %r11), %xmm4     /* B[i-1][j] */
    vmovsd  8(%rbp, %r11), %xmm5     /* B[i+1][j] */

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  .Lconst_0_2, %xmm1, %xmm1

    vmovsd  %xmm1, (%r11, %r11)      /* A[i][j] */

    /* Next column */
    incq    %rax
    cmpq    %r11, %rax
    jle     .Lscalar_loop

.Lnext_row:
    /* Next row */
    incq    %r8
    /* n-2 is the max row index */
    leaq    -2(%r14), %rax
    cmpq    %rax, %r8
    jle     .Lrow_loop

    /* Next step */
    decq    %r13
    cmpq    $0, %r13
    jg      .Lstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
