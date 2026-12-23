/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64, GNU assembler, AT&T syntax, System V ABI.
 * Uses SSE2 for scalar double-precision floating point.
 *
 * Computes one step of a 3D explicit heat equation update (7-point stencil),
 * applied tsteps times. Each time step consists of two passes:
 *   Pass 1: B[i][j][k] = f(A)  for interior points
 *   Pass 2: A[i][j][k] = f(B)  for interior points
 *
 * f(x) at point (i,j,k):
 *   val = 0.875 * x[i][j][k] + 0.125 * (
 *           x[i+1][j][k] + x[i-1][j][k] +
 *           x[i][j+1][k] + x[i][j-1][k] +
 *           x[i][j][k+1] + x[i][j][k-1]
 *         )
 *
 * Memory layout: n x n x n, last index fastest.
 * Element (i,j,k) at byte offset ((i*n + j)*n + k) * 8.
 *
 * System V x86-64 calling convention:
 *   %rdi = tsteps
 *   %rsi = n
 *   %rdx = A
 *   %rcx = B
 */

.text
.globl heat3d
.p2align 4

heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    /* Save arguments into callee-saved / persistent registers */
    movq    %rdi,  %r15        /* r15 = tsteps */
    movq    %rsi,  %r14        /* r14 = n */
    movq    %rdx,  %rbx        /* rbx = A */
    movq    %rcx,  %r12        /* r12 = B */

    /* Precompute strides in bytes */
    movq    %r14, %rax
    shlq    $3,   %rax         /* rax = n * 8 = stride_j */
    movq    %r14, %rcx
    imulq   %r14, %rcx         /* rcx = n * n */
    shlq    $3,   %rcx         /* rcx = n * n * 8 = stride_i */
    movq    %rcx, %r13         /* r13 = stride_i */
    movq    %rax, %r11         /* r11 = stride_j */

    /* Load constant 0.125 into xmm7 (used for all multiplications) */
    movabsq $0x3FC0000000000000, %rax   /* 0.125 as double bit pattern */
    movq    %rax, %xmm7

    /* n - 2 = max interior index */
    movq    %r14, %r10
    subq    $2,    %r10        /* r10 = n-2 */

    /* tsteps outer loop */
.Ltsteps_loop:
    testq   %r15, %r15
    jle     .Ldone

    /* =========================================================
     * Pass 1: compute B from A
     *   src = A (%rbx), dst = B (%r12)
     * ========================================================= */
    movq    %rbx,  %r8         /* r8 = src base (A) */
    movq    %r12,  %r9         /* r9 = dst base (B) */

    /* i loop: i = 1 to n-2 */
    movq    $1,    %rdx        /* rdx = i */
.Li_loop_p1:
    cmpq    %r10, %rdx
    jg      .Li_loop_p1_done

    /* src_i = r8 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r13, %rax         /* rax = i * stride_i */
    leaq    (%r8, %rax, 1), %rax    /* rax = src + i*stride_i */
    movq    %rax, %rcx         /* rcx = src_i_base */

    /* dst_i = r9 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 1), %rax    /* rax = dst + i*stride_i */
    movq    %rax, %rdi         /* rdi = dst_i_base */

    /* j loop: j = 1 to n-2 */
    movq    $1,    %rsi        /* rsi = j */
.Lj_loop_p1:
    cmpq    %r10, %rsi
    jg      .Lj_loop_p1_done

    /* src_ij = rcx + j * stride_j */
    movq    %rsi, %rax
    imulq   %r11, %rax         /* rax = j * stride_j */
    leaq    (%rcx, %rax, 1), %rax    /* rax = src_ij_base */
    movq    %rax, %r8          /* r8 = src_ij_base */

    /* dst_ij = rdi + j * stride_j */
    movq    %rsi, %rax
    imulq   %r11, %rax
    leaq    (%rdi, %rax, 1), %rax    /* rax = dst_ij_base */
    movq    %rax, %r9          /* r9 = dst_ij_base */

    /* k loop: k = 1 to n-2 */
    movq    $1,    %r10        /* r10 = k (reusing r10 temporarily) */
.Lk_loop_p1:
    cmpq    %r10, %r10        /* Wait, this is wrong. I need to compare k to n-2 */
    /* Let me fix: I need a separate register for the loop limit */
    /* Actually, I already have r14 = n, and I can compute n-2 each time or store it */
    /* Let me use a different approach: store n-2 in a register that's not overwritten */
    /* I'll use %r12 temporarily? No, r12 is B. */
    /* Let me reorganize: use %rax for loop limit comparison */
    
    /* Restart: I'll compute the limit once and store in %r11? No, r11 is stride_j. */
    /* Let me just use a local variable on the stack or reload each time. */
    /* For simplicity, I'll reload n-2 each iteration (it's cheap) */
    movq    %r14, %rax
    subq    $2,    %rax        /* rax = n-2 */
    cmpq    %rax, %r10        /* compare k to n-2 */
    jg      .Lk_loop_p1_done

    /* src_k = r8 + k*8 */
    movq    %r10, %rax
    shlq    $3,   %rax         /* rax = k * 8 */
    leaq    (%r8, %rax, 1), %rax    /* rax = &src[i][j][k] */
    movq    %rax, %rcx         /* rcx = src_k pointer */

    /* dst_k = r9 + k*8 */
    movq    %r10, %rax
    shlq    $3,   %rax
    leaq    (%r9, %rax, 1), %rax    /* rax = &dst[i][j][k] */
    movq    %rax, %rdx         /* rdx = dst_k pointer (temporary) */

    /* Load center and 6 neighbors from src */
    movsd   0(%rcx),          %xmm0    /* center */
    
    /* i+1: src_k + stride_i */
    movq    %rcx, %rax
    addq    %r13, %rax
    movsd   0(%rax),          %xmm1    /* i+1 */
    
    /* i-1: src_k - stride_i */
    movq    %rcx, %rax
    subq    %r13, %rax
    movsd   0(%rax),          %xmm2    /* i-1 */
    
    /* j+1: src_k + stride_j */
    movq    %rcx, %rax
    addq    %r11, %rax
    movsd   0(%rax),          %xmm3    /* j+1 */
    
    /* j-1: src_k - stride_j */
    movq    %rcx, %rax
    subq    %r11, %rax
    movsd   0(%rax),          %xmm4    /* j-1 */
    
    /* k+1: src_k + 8 */
    leaq    8(%rcx),          %rax
    movsd   0(%rax),          %xmm5    /* k+1 */
    
    /* k-1: src_k - 8 */
    leaq    -8(%rcx),         %rax
    movsd   0(%rax),          %xmm6    /* k-1 */

    /* sum = (i+1 + i-1) + (j+1 + j-1) + (k+1 + k-1) */
    addsd   %xmm2, %xmm1       /* xmm1 = i+1 + i-1 */
    addsd   %xmm4, %xmm3       /* xmm3 = j+1 + j-1 */
    addsd   %xmm6, %xmm5       /* xmm5 = k+1 + k-1 */
    addsd   %xmm3, %xmm1       /* xmm1 = i_pair + j_pair */
    addsd   %xmm5, %xmm1       /* xmm1 = sum of all 6 neighbors */

    /* val = center + 0.125 * (sum - center) */
    subsd   %xmm0, %xmm1       /* xmm1 = sum - center */
    mulsd   %xmm7, %xmm1       /* xmm1 = 0.125 * (sum - center) */
    addsd   %xmm0, %xmm1       /* xmm1 = result */

    /* Store result */
    movsd   %xmm1, 0(%rdx)

    /* Next k */
    incq    %r10
    jmp     .Lk_loop_p1

.Lk_loop_p1_done:
    /* Next j */
    incq    %rsi
    jmp     .Lj_loop_p1

.Lj_loop_p1_done:
    /* Next i */
    incq    %rdx
    jmp     .Li_loop_p1

.Li_loop_p1_done:

    /* =========================================================
     * Pass 2: compute A from B
     *   src = B (%r12), dst = A (%rbx)
     * ========================================================= */
    movq    %r12,  %r8         /* r8 = src base (B) */
    movq    %rbx,  %r9         /* r9 = dst base (A) */

    /* i loop: i = 1 to n-2 */
    movq    $1,    %rdx        /* rdx = i */
.Li_loop_p2:
    cmpq    %r14, %rax        /* Wait, I need n-2. Let me reload */
    movq    %r14, %rax
    subq    $2,    %rax        /* rax = n-2 */
    cmpq    %rax, %rdx
    jg      .Li_loop_p2_done

    /* src_i = r8 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r8, %rax, 1), %rax
    movq    %rax, %rcx         /* rcx = src_i_base */

    /* dst_i = r9 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 1), %rax
    movq    %rax, %rdi         /* rdi = dst_i_base */

    /* j loop: j = 1 to n-2 */
    movq    $1,    %rsi        /* rsi = j */
.Lj_loop_p2:
    movq    %r14, %rax
    subq    $2,    %rax        /* rax = n-2 */
    cmpq    %rax, %rsi
    jg      .Lj_loop_p2_done

    /* src_ij = rcx + j * stride_j */
    movq    %rsi, %rax
    imulq   %r11, %rax
    leaq    (%rcx, %rax, 1), %rax
    movq    %rax, %r8          /* r8 = src_ij_base */

    /* dst_ij = rdi + j * stride_j */
    movq    %rsi, %rax
    imulq   %r11, %rax
    leaq    (%rdi, %rax, 1), %rax
    movq    %rax, %r9          /* r9 = dst_ij_base */

    /* k loop: k = 1 to n-2 */
    movq    $1,    %r10        /* r10 = k */
.Lk_loop_p2:
    movq    %r14, %rax
    subq    $2,    %rax        /* rax = n-2 */
    cmpq    %rax, %r10
    jg      .Lk_loop_p2_done

    /* src_k = r8 + k*8 */
    movq    %r10, %rax
    shlq    $3,   %rax
    leaq    (%r8, %rax, 1), %rax
    movq    %rax, %rcx         /* rcx = src_k pointer */

    /* dst_k = r9 + k*8 */
    movq    %r10, %rax
    shlq    $3,   %rax
    leaq    (%r9, %rax, 1), %rax
    movq    %rax, %rdx         /* rdx = dst_k pointer (temporary) */

    /* Load center and 6 neighbors from src */
    movsd   0(%rcx),          %xmm0
    movq    %rcx, %rax
    addq    %r13, %rax
    movsd   0(%rax),          %xmm1
    movq    %rcx, %rax
    subq    %r13, %rax
    movsd   0(%rax),          %xmm2
    movq    %rcx, %rax
    addq    %r11, %rax
    movsd   0(%rax),          %xmm3
    movq    %rcx, %rax
    subq    %r11, %rax
    movsd   0(%rax),          %xmm4
    leaq    8(%rcx),          %rax
    movsd   0(%rax),          %xmm5
    leaq    -8(%rcx),         %rax
    movsd   0(%rax),          %xmm6

    /* val = center + 0.125 * (sum - center) */
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm0, %xmm1

    movsd   %xmm1, 0(%rdx)

    incq    %r10
    jmp     .Lk_loop_p2

.Lk_loop_p2_done:
    incq    %rsi
    jmp     .Lj_loop_p2

.Lj_loop_p2_done:
    incq    %rdx
    jmp     .Li_loop_p2

.Li_loop_p2_done:

    /* Decrement tsteps and loop */
    decq    %r15
    jmp     .Ltsteps_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq
