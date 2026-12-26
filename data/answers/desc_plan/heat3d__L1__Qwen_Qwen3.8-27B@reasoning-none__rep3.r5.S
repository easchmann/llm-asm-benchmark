/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64, GNU assembler, AT&T syntax, System V ABI.
 * Uses SSE2 for scalar double-precision floating point.
 *
 * Computes tsteps of a 3D explicit heat equation update.
 * Each time step: first update B from A, then update A from B.
 *
 * f at interior point (i,j,k):
 *   0.125 * (2*center + sum of 6 neighbors)
 *
 * Element (i,j,k) at byte offset ((i*n + j)*n + k) * 8.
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
    movq    %rax, %r11         /* r11 = stride_i */

    /* Load constant 0.125 into xmm7 */
    movabsq $0x3FC0000000000000, %rax
    movq    %rax, %xmm7

    /* n - 2 = max interior index */
    movq    %r14, %rax
    subq    $2,    %rax        /* rax = n-2 */
    movq    %rax, %r10        /* r10 = n-2 */

.Ltsteps_loop:
    testq   %r15, %r15
    jle     .Ldone

    /* =========================================================
     * Pass 1: compute B from A
     *   src = A (%rbx), dst = B (%r12)
     * ========================================================= */
    movq    %rbx,  %r8         /* r8 = src base (A) */
    movq    %r9,   %r9         /* r9 = dst base (B) */

    movq    %r12,  %r9

    /* i loop: i = 1 to n-2 */
    movq    $1,    %rdx        /* rdx = i */
.Li_loop_p1:
    cmpq    %r10, %rdx
    jg      .Li_loop_p1_done

    /* src_i_base = r8 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r11, %rax         /* rax = i * stride_i */
    leaq    (%r8, %rax), %rcx  /* rcx = src_i_base */

    /* dst_i_base = r9 + i * stride_i */
    leaq    (%r9, %rax), %rdi  /* rdi = dst_i_base */

    /* j loop: j = 1 to n-2 */
    movq    $1,    %rsi        /* rsi = j */
.Lj_loop_p1:
    cmpq    %r10, %rsi
    jg      .Lj_loop_p1_done

    /* src_ij_base = rcx + j * stride_j */
    movq    %rsi, %rax
    imulq   %r13, %rax         /* rax = j * stride_j */
    leaq    (%rcx, %rax), %r8  /* r8 = src_ij_base */

    /* dst_ij_base = rdi + j * stride_j */
    leaq    (%rdi, %rax), %r9  /* r9 = dst_ij_base */

    /* k loop: k = 1 to n-2 */
    movq    $1,    %rax        /* rax = k */
.Lk_loop_p1:
    cmpq    %r10, %rax
    jg      .Lk_loop_p1_done

    /* src_k = r8 + k*8 */
    movq    %rax, %rcx
    shlq    $3,   %rcx
    leaq    (%r8, %rcx), %rcx  /* rcx = &src[i][j][k] */

    /* dst_k = r9 + k*8 */
    movq    %rax, %rdx
    shlq    $3,   %rdx
    leaq    (%r9, %rdx), %rdx  /* rdx = &dst[i][j][k] */

    /* Load center and 6 neighbors from src */
    movsd   0(%rcx),          %xmm0    /* center */

    /* i+1: src_k + stride_i */
    leaq    (%rcx, %r11),     %rax
    movsd   0(%rax),          %xmm1    /* i+1 */

    /* i-1: src_k - stride_i */
    movq    %rcx, %rax
    subq    %r11, %rax
    movsd   0(%rax),          %xmm2    /* i-1 */

    /* j+1: src_k + stride_j */
    movq    %rcx, %rax
    addq    %r13, %rax
    movsd   0(%rax),          %xmm3    /* j+1 */

    /* j-1: src_k - stride_j */
    movq    %rcx, %rax
    subq    %r13, %rax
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

    /* val = 0.125 * (2 * center + sum6) */
    movsd   %xmm1, %xmm3       /* xmm3 = sum6 */
    addsd   %xmm0, %xmm0       /* xmm0 = 2 * center */
    addsd   %xmm3, %xmm0       /* xmm0 = 2 * center + sum6 */
    mulsd   %xmm7, %xmm0       /* xmm0 = 0.125 * (2 * center + sum6) */

    /* Store result */
    movsd   %xmm0, 0(%rdx)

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

    /* src_i_base = r8 + i * stride_i */
    movq    %rdx, %rax
    imulq   %r11, %rax         /* rax = i * stride_i */
    leaq    (%r8, %rax), %rcx  /* rcx = src_i_base */

    /* dst_i_base = r9 + i * stride_i */
    leaq    (%r9, %rax), %rdi  /* rdi = dst_i_base */

    /* j loop: j = 1 to n-2 */
    movq    $1,    %rsi        /* rsi = j */
.Lj_loop_p2:
    cmpq    %r10, %rsi
    jg      .Lj_loop_p2_done

    /* src_ij_base = rcx + j * stride_j */
    movq    %rsi, %rax
    imulq   %r13, %rax         /* rax = j * stride_j */
    leaq    (%rcx, %rax), %r8  /* r8 = src_ij_base */

    /* dst_ij_base = rdi + j * stride_j */
    leaq    (%rdi, %rax), %r9  /* r9 = dst_ij_base */

    /* k loop: k = 1 to n-2 */
    movq    $1,    %rax        /* rax = k */
.Lk_loop_p2:
    cmpq    %r10, %rax
    jg      .Lk_loop_p2_done

    /* src_k = r8 + k*8 */
    movq    %rax, %rcx
    shlq    $3,   %rcx
    leaq    (%r8, %rcx), %rcx  /* rcx = &src[i][j][k] */

    /* dst_k = r9 + k*8 */
    movq    %rax, %rdx
    shlq    $3,   %rdx
    leaq    (%r9, %rdx), %rdx  /* rdx = &dst[i][j][k] */

    /* Load center and 6 neighbors from src */
    movsd   0(%rcx),          %xmm0    /* center */

    /* i+1: src_k + stride_i */
    leaq    (%rcx, %r11),     %rax
    movsd   0(%rax),          %xmm1    /* i+1 */

    /* i-1: src_k - stride_i */
    movq    %rcx, %rax
    subq    %r11, %rax
    movsd   0(%rax),          %xmm2    /* i-1 */

    /* j+1: src_k + stride_j */
    movq    %rcx, %rax
    addq    %r13, %rax
    movsd   0(%rax),          %xmm3    /* j+1 */

    /* j-1: src_k - stride_j */
    movq    %rcx, %rax
    subq    %r13, %rax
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

    /* val = 0.125 * (2 * center + sum6) */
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
