/* mvt.S - Matrix-Vector Transpose operations */
/* void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) */

.section .text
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

    /* Argument assignment (System V AMD64 ABI) */
    /* RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A */
    movq    %rdi, %rbx        /* RBX = n (callee-saved) */
    movq    %rsi, %r15        /* R15 = x1 base */
    movq    %rdx, %rbp        /* RBP = x2 base */
    movq    %rcx, %r13        /* R13 = y_1 base */
    movq    %r8,  %r14        /* R14 = y_2 base */
    movq    %r9,  %r12        /* R12 = A base */

    /* Precompute constants */
    leaq    (,%rbx,8), %r10   /* R10 = stride = n * 8 (bytes per row) */
    movq    %rbx, %r11
    andq    $-4, %r11         /* R11 = vector_limit = n & ~3 (largest multiple of 4 <= n) */

    /* ============================================================
     * Part 1: x1 += A * y_1   (row-wise matrix-vector product)
     * ============================================================ */
    movq    %r12, %rsi        /* RSI = row_ptr (current row of A) */
    xorq    %rdi, %rdi        /* RDI = i = 0 */

.L_part1_outer:
    vxorpd  %ymm0, %ymm0, %ymm0        /* YMM0 = accumulator (4 doubles) */
    xorq    %rcx, %rcx                 /* RCX = j = 0 */

    /* Vectorized inner loop (4 doubles per iteration) */
.L_part1_vec:
    vmovupd (%r13,%rcx,8), %ymm1       /* Load y_1[j:j+3] */
    vmovupd (%rsi,%rcx,8), %ymm2       /* Load A[i, j:j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2        /* YMM2 = A * y_1 */
    vaddpd  %ymm2, %ymm0, %ymm0        /* Accumulate */
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jl      .L_part1_vec

    /* Horizontal reduction of YMM0 (4 elements) to scalar in XMM0 */
    vextractf128 $1, %ymm0, %xmm1      /* XMM1 = high 128 bits (elements 2,3) */
    vaddpd       %xmm1, %xmm0, %xmm0   /* XMM0 = [0+2, 1+3] */
    vhaddpd      %xmm0, %xmm0, %xmm0   /* XMM0 = [sum, sum] */

    /* Scalar cleanup for remaining elements (n % 4 != 0) */
.L_part1_scalar:
    cmpq    %rbx, %rcx
    jge     .L_part1_scalar_end
    vmovsd  (%r13,%rcx,8), %xmm1       /* Load y_1[j] */
    vmovsd  (%rsi,%rcx,8), %xmm2       /* Load A[i,j] */
    vmulsd  %xmm2, %xmm1, %xmm1        /* xmm1 = A[i,j] * y_1[j] */
    vaddsd  %xmm1, %xmm0, %xmm0        /* Accumulate */
    incq    %rcx
    jmp     .L_part1_scalar
.L_part1_scalar_end:

    /* Update x1[i] += sum */
    vmovsd  (%r15,%rdi,8), %xmm1       /* Load x1[i] */
    vaddsd  %xmm0, %xmm1, %xmm1        /* Add accumulated sum */
    vmovsd  %xmm1, (%r15,%rdi,8)       /* Store back */

    /* Advance to next row */
    addq    %r10, %rsi                 /* row_ptr += stride */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_part1_outer

    /* ============================================================
     * Part 2: x2 += A^T * y_2  (column-wise, done as row-wise rank-1 updates)
     * ============================================================ */
    movq    %r12, %rdx        /* RDX = row_ptr (reset to start of A) */
    xorq    %rdi, %rdi        /* RDI = j = 0 */

.L_part2_outer:
    /* Broadcast y_2[j] to all lanes of YMM3, also keep in XMM6 for scalar */
    vbroadcastsd (%r14,%rdi,8), %ymm3
    vmovsd       (%r14,%rdi,8), %xmm6
    xorq         %rcx, %rcx                /* RCX = i = 0 */

    /* Skip vector loop entirely if n < 4 to avoid speculative execution issues */
    cmpq    $4, %rbx
    jl      .L_part2_scalar

    /* Vectorized inner loop (4 doubles per iteration) */
.L_part2_vec:
    vmovupd (%rbp,%rcx,8), %ymm4       /* Load x2[i:i+3] */
    vmovupd (%rdx,%rcx,8), %ymm5       /* Load A[j, i:i+3] */
    vmulpd  %ymm3, %ymm5, %ymm5        /* YMM5 = A[j,i:i+3] * y_2[j] */
    vaddpd  %ymm5, %ymm4, %ymm4        /* YMM4 = x2 + ... */
    vmovupd %ymm4, (%rbp,%rcx,8)       /* Store updated x2[i:i+3] */
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jl      .L_part2_vec

    /* Scalar cleanup for remaining elements */
.L_part2_scalar:
    cmpq    %rbx, %rcx
    jge     .L_part2_scalar_end
    vmovsd  (%rbp,%rcx,8), %xmm4       /* Load x2[i] */
    vmovsd  (%rdx,%rcx,8), %xmm5       /* Load A[j,i] */
    vmulsd  %xmm6, %xmm5, %xmm5        /* xmm5 = A[j,i] * y_2[j] */
    vaddsd  %xmm5, %xmm4, %xmm4        /* Accumulate */
    vmovsd  %xmm4, (%rbp,%rcx,8)       /* Store back */
    incq    %rcx
    jmp     .L_part2_scalar
.L_part2_scalar_end:

    /* Advance to next row of A */
    addq    %r10, %rdx                 /* row_ptr += stride */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_part2_outer

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
