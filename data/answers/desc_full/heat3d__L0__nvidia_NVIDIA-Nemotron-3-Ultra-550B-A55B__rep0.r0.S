/* 
 * 3D Heat Equation Solver - AVX2 Implementation
 * 
 * void heat3d(long tsteps, long n, double *A, double *B)
 * 
 * Computes tsteps iterations of the 3D heat equation on n x n x n arrays.
 * Uses AVX2 (256-bit) vectorization for the innermost loop.
 */

.section .rodata
.align 32
.LC0:  /* 0.125 = 1/8 */
    .double 0.125, 0.125, 0.125, 0.125
.LC1:  /* 0.25 = 1/4 */
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rsi, %r12            /* r12 = n */
    movq    %rdx, %r8             /* r8  = src (A) */
    movq    %rcx, %r9             /* r9  = dst (B) */
    movq    %rdi, %rax
    shlq    $1, %rax              /* rax = 2 * tsteps */
    movq    %rax, %r15            /* r15 = phase counter (2*tsteps) */

    /* Compute strides in bytes */
    movq    %r12, %rax
    imulq   %r12, %rax            /* rax = n * n */
    shlq    $3, %rax              /* rax = n * n * 8 = stride_i_bytes */
    movq    %rax, %r14            /* r14 = stride_i_bytes */
    movq    %r12, %rax
    shlq    $3, %rax              /* rax = n * 8 = stride_j_bytes */
    movq    %rax, %r13            /* r13 = stride_j_bytes */

    /* Load vector constants */
    vmovapd .LC0(%rip), %ymm7     /* ymm7 = 0.125 */
    vmovapd .LC1(%rip), %ymm8     /* ymm8 = 0.25 */

.phase_loop:
    /* ============================================================
     * Update kernel: compute dst from src for all interior points
     * ============================================================ */
    /* i loop: i = 1 .. n-2 */
    movq    $1, %rbx              /* i = 1 */
    movq    %r12, %rax
    subq    $2, %rax
    movq    %rax, %r10            /* r10 = n-2 (limit for i) */

.i_loop:
    cmpq    %r10, %rbx
    jg      .i_loop_end

    /* base_i_src = src + i * stride_i_bytes */
    movq    %r8, %rax
    movq    %rbx, %rcx
    imulq   %r14, %rcx            /* rcx = i * stride_i_bytes */
    addq    %rcx, %rax            /* rax = base_i_src */

    /* base_i_dst = dst + i * stride_i_bytes */
    movq    %r9, %rdx
    addq    %rcx, %rdx            /* rdx = base_i_dst */

    /* j loop: j = 1 .. n-2 */
    movq    $1, %rbp              /* j = 1 */
    movq    %r12, %rax
    subq    $2, %rax
    movq    %rax, %r11            /* r11 = n-2 (limit for j) */

.j_loop:
    cmpq    %r11, %rbp
    jg      .j_loop_end

    /* ------------------------------------------------------------
     * Compute row pointers for current (i,j)
     * ------------------------------------------------------------ */
    /* row_i_j_src = base_i_src + j * stride_j_bytes */
    movq    %rax, %rsi            /* base_i_src */
    movq    %rbp, %rcx
    imulq   %r13, %rcx            /* rcx = j * stride_j_bytes */
    addq    %rcx, %rsi            /* rsi = row_i_j_src */

    /* row_i_jm1_src = row_i_j_src - stride_j_bytes */
    leaq    -0(%r13, %rsi), %rdi  /* rdi = row_i_jm1_src */

    /* row_i_jp1_src = row_i_j_src + stride_j_bytes */
    leaq    0(%r13, %rsi), %r10   /* r10 = row_i_jp1_src */

    /* row_im1_j_src = row_i_j_src - stride_i_bytes */
    movq    %rsi, %r11
    subq    %r14, %r11            /* r11 = row_im1_j_src */

    /* row_ip1_j_src = row_i_j_src + stride_i_bytes */
    movq    %rsi, %rax
    addq    %r14, %rax            /* rax = row_ip1_j_src */

    /* dst_row = base_i_dst + j * stride_j_bytes */
    leaq    (%rdx, %rcx), %rcx    /* rcx = dst_row */

    /* ------------------------------------------------------------
     * Vectorized k loop (step 4) + scalar cleanup
     * ------------------------------------------------------------ */
    /* Save src/dst to free r8,r9 for limits */
    pushq   %r8
    pushq   %r9

    /* r8 = n-2, r9 = n-5 */
    movq    %r12, %r8
    subq    $2, %r8               /* r8 = n-2 */
    movq    $1, %rdx              /* k = 1 */
    movq    %r8, %r9
    subq    $3, %r9               /* r9 = n-5 */

.vec_loop:
    cmpq    %r9, %rdx
    jg      .vec_loop_end

    /* Load 7 vectors (unaligned) */
    vmovupd (%rsi, %rdx, 8), %ymm0      /* center */
    vmovupd -8(%rsi, %rdx, 8), %ymm1    /* k-1 */
    vmovupd 8(%rsi, %rdx, 8), %ymm2     /* k+1 */
    vmovupd (%rdi, %rdx, 8), %ymm3      /* j-1 */
    vmovupd (%r10, %rdx, 8), %ymm4      /* j+1 */
    vmovupd (%r11, %rdx, 8), %ymm5      /* i-1 */
    vmovupd (%rax, %rdx, 8), %ymm6      /* i+1 */

    /* sum = (k-1)+(k+1) + (j-1)+(j+1) + (i-1)+(i+1) */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* result = 0.125 * sum + 0.25 * center */
    vmulpd  %ymm7, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1

    /* Store result */
    vmovupd %ymm1, (%rcx, %rdx, 8)

    addq    $4, %rdx
    jmp     .vec_loop

.vec_loop_end:
    /* Scalar cleanup for remaining k */
    popq    %r9
    popq    %r8

    /* r8 still holds n-2 (limit) */
.scalar_loop:
    cmpq    %r8, %rdx
    jg      .scalar_loop_end

    /* Load 7 doubles */
    movsd   (%rsi, %rdx, 8), %xmm0      /* center */
    movsd   -8(%rsi, %rdx, 8), %xmm1    /* k-1 */
    movsd   8(%rsi, %rdx, 8), %xmm2     /* k+1 */
    movsd   (%rdi, %rdx, 8), %xmm3      /* j-1 */
    movsd   (%r10, %rdx, 8), %xmm4      /* j+1 */
    movsd   (%r11, %rdx, 8), %xmm5      /* i-1 */
    movsd   (%rax, %rdx, 8), %xmm6      /* i+1 */

    /* sum = (k-1)+(k+1) + (j-1)+(j+1) + (i-1)+(i+1) */
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    /* result = 0.125 * sum + 0.25 * center */
    mulsd   %xmm7, %xmm1
    mulsd   %xmm8, %xmm0
    addsd   %xmm0, %xmm1

    /* Store */
    movsd   %xmm1, (%rcx, %rdx, 8)

    incq    %rdx
    jmp     .scalar_loop

.scalar_loop_end:
    /* Next j */
    incq    %rbp
    jmp     .j_loop

.j_loop_end:
    /* Next i */
    incq    %rbx
    jmp     .i_loop

.i_loop_end:
    /* Swap src and dst for next phase */
    movq    %r8, %r10
    movq    %r9, %r8
    movq    %r10, %r9

    /* Decrement phase counter */
    decq    %r15
    jnz     .phase_loop

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
