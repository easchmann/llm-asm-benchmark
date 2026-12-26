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

    /* Save arguments into callee-saved registers */
    movq    %rdi,  %r15        /* r15 = tsteps */
    movq    %rsi,  %r14        /* r14 = n */
    movq    %rdx,  %rbx        /* rbx = A */
    movq    %rcx,  %r12        /* r12 = B */

    /* Precompute strides in bytes */
    movq    %r14, %rax
    shlq    $3,   %rax         /* rax = n * 8 = stride_j */
    movq    %rax, %r13         /* r13 = stride_j */
    
    movq    %r14, %rax
    imulq   %r14, %rax         /* rax = n * n */
    shlq    $3,   %rax         /* rax = n * n * 8 = stride_i */
    movq    %rax, %r11         /* r11 = stride_i (caller-saved, safe) */

    /* Load constant 0.125 into xmm7 */
    movabsq $0x3FC0000000000000, %rax   /* 0.125 as double bit pattern */
    movq    %rax, %xmm7

    /* n - 2 = max interior index */
    movq    %r14, %rax
    subq    $2,    %rax        /* rax = n-2 */
    movq    %rax, %r10        /* r10 = n-2 (caller-saved, safe) */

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
    imulq   %r11, %rax         /* rax = i * stride_i */
    leaq    (%r8, %rax, 1), %rax    /* rax = src + i*stride_i */
    movq    %rax, %rcx         /* rcx = src_i_base */

    /* dst_i = r9 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r11, %rax
    leaq    (%r9, %rax, 1), %rax    /* rax = dst + i*stride_i */
    movq    %rax, %rdi         /* rdi = dst_i_base */

    /* j loop: j = 1 to n-2 */
    movq    $1,    %rsi        /* rsi = j */
.Lj_loop_p1:
    cmpq    %r10, %rsi
    jg      .Lj_loop_p1_done

    /* src_ij = rcx + j * stride_j */
    movq    %rsi, %rax
    imulq   %r13, %rax         /* rax = j * stride_j */
    leaq    (%rcx, %rax, 1), %rax    /* rax = src_ij_base */
    movq    %rax, %r8          /* r8 = src_ij_base */

    /* dst_ij = rdi + j * stride_j */
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%rdi, %rax, 1), %rax    /* rax = dst_ij_base */
    movq    %rax, %r9          /* r9 = dst_ij_base */

    /* k loop: k = 1 to n-2 */
    movq    $1,    %rax        /* rax = k */
.Lk_loop_p1:
    cmpq    %r10, %rax        /* compare k to n-2 */
    jg      .Lk_loop_p1_done

    /* src_k = r8 + k*8 */
    movq    %rax, %rcx
    shlq    $3,   %rcx         /* rcx = k * 8 */
    leaq    (%r8, %rcx, 1), %rcx    /* rcx = &src[i][j][k] */

    /* dst_k = r9 + k*8 */
    movq    %rax, %rdx
    shlq    $3,   %rdx
    leaq    (%r9, %rdx, 1), %rdx    /* rdx = &dst[i][j][k] */

    /* Load center and 6 neighbors from src */
    movsd   0(%rcx),          %xmm0    /* center */
    
    /* i+1: src_k + stride_i */
    leaq    (%rcx, %r11),     %rdx
    movsd   0(%rdx),          %xmm1    /* i+1 */
    
    /* i-1: src_k - stride_i */
    leaq    (%rcx, %r11, -1), %rdx
    movsd   0(%rdx),          %xmm2    /* i-1 */
    
    /* j+1: src_k + stride_j */
    leaq    (%rcx, %r13),     %rdx
    movsd   0(%rdx),          %xmm3    /* j+1 */
    
    /* j-1: src_k - stride_j */
    leaq    (%rcx, %r13, -1), %rdx
    movsd   0(%rdx),          %xmm4    /* j-1 */
    
    /* k+1: src_k + 8 */
    leaq    8(%rcx),          %rdx
    movsd   0(%rdx),          %xmm5    /* k+1 */
    
    /* k-1: src_k - 8 */
    leaq    -8(%rcx),         %rdx
    movsd   0(%rdx),          %xmm6    /* k-1 */

    /* sum = (i+1 + i-1) + (j+1 + j-1) + (k+1 + k-1) */
    addsd   %xmm2, %xmm1       /* xmm1 = i+1 + i-1 */
    addsd   %xmm4, %xmm3       /* xmm3 = j+1 + j-1 */
    addsd   %xmm6, %xmm5       /* xmm5 = k+1 + k-1 */
    addsd   %xmm3, %xmm1       /* xmm1 = i_pair + j_pair */
    addsd   %xmm5, %xmm1       /* xmm1 = sum of all 6 neighbors */

    /* val = center + 0.125 * (sum - 3*center) */
    /*     = 0.875 * center + 0.125 * sum */
    /* Using: val = 0.125 * (center + sum) + 0.75 * center? No. */
    /* val = 0.125 * sum + 0.875 * center */
    /* Let's do: 0.125 * (sum + center) is 0.125*sum + 0.125*center */
    /* Then add 0.75 * center? */
    /* Easier: sum6 = i1+i-1+j1+j-1+k1+k-1 */
    /* result = center + 0.125*(sum6 - 3*center)? No. */
    /* Original formula: center + 0.125*(i1-2c+i-1) + ... */
    /* = center + 0.125*(i1+i-1-2c) + 0.125*(j1+j-1-2c) + 0.125*(k1+k-1-2c) */
    /* = center + 0.125*(i1+i-1+j1+j-1+k1+k-1 - 6c) */
    /* = center + 0.125*(sum6 - 6c) */
    /* = c + 0.125*sum6 - 0.75c */
    /* = 0.25c + 0.125*sum6 */
    /* = 0.125 * (2c + sum6) */
    /* Let's check: 0.125*(2c + sum6) = 0.25c + 0.125*sum6. Correct. */
    
    /* So we need 2*center + sum6 */
    movsd   %xmm0, %xmm1       /* xmm1 = center */
    addsd   %xmm0, %xmm1       /* xmm1 = 2*center */
    addsd   %xmm0, %xmm1       /* Wait, I already added center to itself? */
    /* Let's restart the calculation in xmm1 which holds sum6 currently? No, xmm1 was overwritten? */
    /* In my code above: */
    /* xmm1 held i+1, then became i+1+i-1. */
    /* So xmm1 is the sum of 6 neighbors. */
    /* I need to compute 0.125 * (2*center + sum6) */
    
    /* Let's use a new register or overwrite. */
    /* sum6 is in xmm1. */
    /* center is in xmm0. */
    
    /* Compute 2*center */
    movsd   %xmm0, %xmm3       /* save sum6? No, xmm3 is free? Yes. */
    /* Wait, I need sum6. It is in xmm1. */
    /* Let's move sum6 to a register we can use. */
    movsd   %xmm1, %xmm3       /* xmm3 = sum6 */
    
    /* Compute 2 * center */
    addsd   %xmm0, %xmm0       /* xmm0 = 2 * center */
    addsd   %xmm3, %xmm0       /* xmm0 = 2 * center + sum6 */
    mulsd   %xmm7, %xmm0       /* xmm0 = 0.125 * (2 * center + sum6) */
    
    /* Store result */
    movsd   %xmm0, 0(%rdx)     /* rdx is still dst_k pointer? Yes, from earlier. */

    /* Next k */
    incq    %rax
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
    cmpq    %r10, %rdx
    jg      .Li_loop_p2_done

    /* src_i = r8 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r11, %rax         /* rax = i * stride_i */
    leaq    (%r8, %rax, 1), %rax    /* rax = src + i*stride_i */
    movq    %rax, %rcx         /* rcx = src_i_base */

    /* dst_i = r9 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r11, %rax
    leaq    (%r9, %rax, 1), %rax    /* rax = dst + i*stride_i */
    movq    %rax, %rdi         /* rdi = dst_i_base */

    /* j loop: j = 1 to n-2 */
    movq    $1,    %rsi        /* rsi = j */
.Lj_loop_p2:
    cmpq    %r10, %rsi
    jg      .Lj_loop_p2_done

    /* src_ij = rcx + j * stride_j */
    movq    %rsi, %rax
    imulq   %r13, %rax         /* rax = j * stride_j */
    leaq    (%rcx, %rax, 1), %rax    /* rax = src_ij_base */
    movq    %rax, %r8          /* r8 = src_ij_base */

    /* dst_ij = rdi + j * stride_j */
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%rdi, %rax, 1), %rax    /* rax = dst_ij_base */
    movq    %rax, %r9          /* r9 = dst_ij_base */

    /* k loop: k = 1 to n-2 */
    movq    $1,    %rax        /* rax = k */
.Lk_loop_p2:
    cmpq    %r10, %rax        /* compare k to n-2 */
    jg      .Lk_loop_p2_done

    /* src_k = r8 + k*8 */
    movq    %rax, %rcx
    shlq    $3,   %rcx         /* rcx = k * 8 */
    leaq    (%r8, %rcx, 1), %rcx    /* rcx = &src[i][j][k] */

    /* dst_k = r9 + k*8 */
    movq    %rax, %rdx
    shlq    $3,   %rdx
    leaq    (%r9, %rdx, 1), %rdx    /* rdx = &dst[i][j][k] */

    /* Load center and 6 neighbors from src */
    movsd   0(%rcx),          %xmm0    /* center */
    
    /* i+1: src_k + stride_i */
    leaq    (%rcx, %r11),     %rdx
    movsd   0(%rdx),          %xmm1    /* i+1 */
    
    /* i-1: src_k - stride_i */
    leaq    (%rcx, %r11, -1), %rdx
    movsd   0(%rdx),          %xmm2    /* i-1 */
    
    /* j+1: src_k + stride_j */
    leaq    (%rcx, %r13),     %rdx
    movsd   0(%rdx),          %xmm3    /* j+1 */
    
    /* j-1: src_k - stride_j */
    leaq    (%rcx, %r13, -1), %rdx
    movsd   0(%rdx),          %xmm4    /* j-1 */
    
    /* k+1: src_k + 8 */
    leaq    8(%rcx),          %rdx
    movsd   0(%rdx),          %xmm5    /* k+1 */
    
    /* k-1: src_k - 8 */
    leaq    -8(%rcx),         %rdx
    movsd   0(%rdx),          %xmm6    /* k-1 */

    /* sum6 = i+1 + i-1 + j+1 + j-1 + k+1 + k-1 */
    addsd   %xmm2, %xmm1       /* xmm1 = i+1 + i-1 */
    addsd   %xmm4, %xmm3       /* xmm3 = j+1 + j-1 */
    addsd   %xmm6, %xmm5       /* xmm5 = k+1 + k-1 */
    addsd   %xmm3, %xmm1       /* xmm1 = i_pair + j_pair */
    addsd   %xmm5, %xmm1       /* xmm1 = sum6 */

    /* result = 0.125 * (2 * center + sum6) */
    movsd   %xmm1, %xmm3       /* xmm3 = sum6 */
    addsd   %xmm0, %xmm0       /* xmm0 = 2 * center */
    addsd   %xmm3, %xmm0       /* xmm0 = 2 * center + sum6 */
    mulsd   %xmm7, %xmm0       /* xmm0 = 0.125 * (2 * center + sum6) */
    
    /* Store result */
    movsd   %xmm0, 0(%rdx)

    incq    %rax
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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq
