.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    /* Arguments:
     *   %rdi = tsteps (long)
     *   %rsi = n      (long)
     *   %rdx = A      (double*)
     *   %rcx = B      (double*)
     */

    /* Early exit if n < 3 or tsteps < 1 (should not happen per spec) */
    cmpq    $3, %rsi
    jl      .return
    cmpq    $1, %rdi
    jl      .return

    /* Compute interior element count = n - 2 */
    movq    %rsi, %rbx
    subq    $2, %rbx                /* %rbx = n - 2 */

    /* Vector loop count = (n-2) / 4, remainder = (n-2) % 4 */
    movq    %rbx, %rbp
    shrq    $2, %rbp                /* %rbp = vector_count */
    andq    $3, %rbx                /* %rbx = remainder */

    /* Save constants for loops */
    movq    %rbx, %r12              /* %r12 = remainder */
    movq    %rbp, %r13
    shlq    $5, %r13                /* %r13 = vector_byte_limit = vector_count * 32 */

    /* Broadcast 1/3 to YMM3 using AVX2 (register source) */
    movabsq $0x3fd5555555555555, %rax   /* 1.0/3.0 as integer */
    vmovq   %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3       /* AVX2: broadcast to all 4 lanes */

.outer_loop:
    /* ---------- Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---------- */
    /* Vectorized part: process 4 doubles per iteration */
    xorq    %r10, %r10              /* byte offset for A[i-1] */

.vec_ab:
    /* Load three overlapping vectors: A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    vmovupd (%rdx, %r10), %ymm0
    vmovupd 8(%rdx, %r10), %ymm1
    vmovupd 16(%rdx, %r10), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    /* Store to B[i..i+3] */
    vmovupd %ymm0, 8(%rcx, %r10)
    addq    $32, %r10
    cmpq    %r13, %r10
    jne     .vec_ab

    /* Scalar remainder part */
    testq   %r12, %r12
    jz      .scalar_ab_done
    leaq    8(%r13), %r10           /* byte offset for first remainder A[i] */
    movq    %r12, %rbx              /* remainder counter */

.scalar_ab:
    vmovsd  -8(%rdx, %r10), %xmm0   /* A[i-1] */
    vaddsd  (%rdx, %r10), %xmm0, %xmm0  /* + A[i] */
    vaddsd  8(%rdx, %r10), %xmm0, %xmm0 /* + A[i+1] */
    vmulsd  %xmm3, %xmm0, %xmm0     /* * 1/3 */
    vmovsd  %xmm0, (%rcx, %r10)     /* B[i] */
    addq    $8, %r10
    decq    %rbx
    jnz     .scalar_ab

.scalar_ab_done:

    /* ---------- Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---------- */
    /* Vectorized part */
    xorq    %r10, %r10

.vec_ba:
    vmovupd (%rcx, %r10), %ymm0     /* B[i-1 .. i+2] */
    vmovupd 8(%rcx, %r10), %ymm1    /* B[i   .. i+3] */
    vmovupd 16(%rcx, %r10), %ymm2   /* B[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx, %r10)    /* Store to A[i .. i+3] */
    addq    $32, %r10
    cmpq    %r13, %r10
    jne     .vec_ba

    /* Scalar remainder part */
    testq   %r12, %r12
    jz      .scalar_ba_done
    leaq    8(%r13), %r10
    movq    %r12, %rbx

.scalar_ba:
    vmovsd  -8(%rcx, %r10), %xmm0   /* B[i-1] */
    vaddsd  (%rcx, %r10), %xmm0, %xmm0  /* + B[i] */
    vaddsd  8(%rcx, %r10), %xmm0, %xmm0 /* + B[i+1] */
    vmulsd  %xmm3, %xmm0, %xmm0     /* * 1/3 */
    vmovsd  %xmm0, (%rdx, %r10)     /* A[i] */
    addq    $8, %r10
    decq    %rbx
    jnz     .scalar_ba

.scalar_ba_done:

    /* Decrement tsteps and loop */
    decq    %rdi
    jnz     .outer_loop

.return:
    /* Epilogue */
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d

/* No .rodata section needed; constant loaded via immediate */
