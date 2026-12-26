    .text
    .globl gesummv

gesummv:
    /*
     * void gesummv(long n, double alpha, double beta, const double *A,
     *              const double *B, double *tmp, const double *x, double *y)
     *
     * System V AMD64:
     *   rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
     *   xmm0 = alpha, xmm1 = beta
     */

    /* Save callee-saved registers we'll use */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp          /* 32 bytes: alpha(8), beta(8), y_ptr(8), padding(8) */

    /* Save alpha and beta on stack (xmm0, xmm1 are caller-saved, we overwrite them) */
    movsd   %xmm0, (%rsp)         /* [rsp+0]  = alpha */
    movsd   %xmm1, 8(%rsp)        /* [rsp+8]  = beta */
    movq    %r9, 16(%rsp)         /* [rsp+16] = y pointer */

    /* Load arguments into callee-saved registers */
    movq    %rdi, %r12            /* r12 = n */
    movq    %rsi, %r13            /* r13 = A */
    movq    %rdx, %r14            /* r14 = B */
    movq    %rcx, %r15            /* r15 = tmp */
    movq    %r8, %rbx             /* rbx = x */

    /* If n == 0, just return */
    testq   %r12, %r12
    je      .Lexit

    xorq    %rdi, %rdi            /* rdi = i (row index) = 0 */

    /* Precompute row stride in bytes: 8*n */
    movq    %r12, %r10
    shlq    $3, %r10              /* r10 = 8 * n (stride in bytes) */

.Lrow_loop:
    /* rdi = i, check if i < n */
    cmpq    %r12, %rdi
    jge     .Lexit

    /* Compute current row pointers */
    /* A_row = A + i * 8 * n = r13 + i * r10 */
    /* B_row = B + i * 8 * n = r14 + i * r10 */
    /* We'll use lea with scaled index, but r10 is already 8*n so we need i*8*n */
    /* Let's compute offset = i * 8 * n */
    movq    %r12, %rax
    imulq   %rdi, %rax            /* rax = i * n */
    shlq    $3, %rax              /* rax = i * n * 8 = byte offset */
    leaq    (%r13, %rax), %rsi    /* rsi = A_row */
    leaq    (%r14, %rax), %rdx    /* rdx = B_row */

    /* Zero accumulators for A*x and B*x */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = 0 (A*x accumulator) */
    vxorpd  %ymm1, %ymm1, %ymm1     /* ymm1 = 0 (B*x accumulator) */

    /* Vector part: process 4 columns at a time */
    movq    %r12, %r11
    andq    $-4, %r11             /* r11 = n & ~3 = n & -4 (vector count * 4) */
    xorq    %rcx, %rcx            /* rcx = 0 (column index for vector loop) */

    cmpq    $0, %r11
    je      .Lscalar_start

.Lvec_loop:
    /* Load 4 doubles from A_row + rcx*8 */
    vmovupd (%rsi, %rcx, 8), %ymm2
    /* Load 4 doubles from B_row + rcx*8 */
    vmovupd (%rdx, %rcx, 8), %ymm3
    /* Load 4 doubles from x + rcx*8 */
    vmovupd (%rbx, %rcx, 8), %ymm4

    /* ymm0 += ymm2 * ymm4  (A*x) */
    vmulpd  %ymm4, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    /* ymm1 += ymm3 * ymm4  (B*x) */
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    addq    $4, %rcx
    cmpq    %r11, %rcx
    jl      .Lvec_loop

    /* Reduce vector accumulators to scalars */
    /* ymm0: sum of A*x for vector part */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd    %xmm2, %xmm0, %xmm0
    /* xmm0 = [a+c, b+d] where a,b,c,d are the 4 elements */
    vshufpd   $5, %xmm0, %xmm0, %xmm0
    haddpd    %xmm0, %xmm0
    /* xmm0 = total A*x sum for vector part */

    /* ymm1: sum of B*x for vector part */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd    %xmm2, %xmm1, %xmm1
    vshufpd   $5, %xmm1, %xmm1, %xmm1
    haddpd    %xmm1, %xmm1
    /* xmm1 = total B*x sum for vector part */

.Lscalar_start:
    /* rcx = number of columns already processed (0 or r11) */
    /* Process remaining columns from rcx to n-1 */
    cmpq    %r12, %rcx
    je      .Lfinish_row

.Lscalar_loop:
    /* Load A[i][rcx], B[i][rcx], x[rcx] */
    movsd   (%rsi, %rcx, 8), %xmm2
    movsd   (%rdx, %rcx, 8), %xmm3
    movsd   (%rbx, %rcx, 8), %xmm4

    /* xmm0 += A[i][rcx] * x[rcx] */
    vmulpd  %xmm4, %xmm2, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0

    /* xmm1 += B[i][rcx] * x[rcx] */
    vmulpd  %xmm4, %xmm3, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1

    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .Lscalar_loop

.Lfinish_row:
    /* xmm0 = sum of A*x for this row */
    /* xmm1 = sum of B*x for this row */

    /* Store tmp[i] = xmm0 */
    movsd   %xmm0, (%r15, %rdi, 8)

    /* y[i] = alpha * xmm0 + beta * xmm1 */
    /* Load alpha and beta */
    movsd   (%rsp), %xmm2            /* xmm2 = alpha */
    movsd   8(%rsp), %xmm3           /* xmm3 = beta */

    /* xmm0 = alpha * xmm0 + beta * xmm1 */
    /* vfmadd231sd %xmm3, %xmm1, %xmm0: xmm0 = xmm3*xmm1 + xmm0 = beta*xmm1 + (alpha*xmm0)? 
       No, xmm0 currently has sum_A, not alpha*sum_A.
       We need: y[i] = alpha * sum_A + beta * sum_B
       
       Let's do it explicitly:
       xmm2 = alpha * xmm0
       then y[i] = xmm2 + beta * xmm1 */
    vmulsd  %xmm2, %xmm0, %xmm0     /* xmm0 = alpha * sum_A */
    vfmadd231sd %xmm3, %xmm1, %xmm0 /* xmm0 = alpha*sum_A + beta*sum_B */

    /* Store y[i] */
    movq    16(%rsp), %rcx           /* load y pointer */
    movsd   %xmm0, (%rcx, %rdi, 8)

    addq    $1, %rdi
    jmp     .Lrow_loop

.Lexit:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret
