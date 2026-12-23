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
.LC_0125:                 /* 0.125 = 1/8 */
    .double 0.125, 0.125, 0.125, 0.125
.LC_025:                  /* 0.25 = 1/4 */
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers (RBX, RBP, R12-R15)
     * Stack: 6 registers * 8 = 48 bytes. Align to 16 bytes by
     * adding 32 bytes padding (sub $32, %rsp) -> total 80 bytes.
     * ------------------------------------------------------------ */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp             /* 48 + 32 = 80, 16-byte aligned */

    /* ------------------------------------------------------------
     * Argument setup (System V AMD64 ABI):
     *   RDI = tsteps, RSI = n, RDX = A, RCX = B
     * ------------------------------------------------------------ */
    movq    %rsi, %r12            /* r12 = n (callee-saved) */
    movq    %rdx, %r13            /* r13 = src (A) */
    movq    %rcx, %r14            /* r14 = dst (B) */
    movq    %rdi, %r15            /* r15 = tsteps */

    /* ------------------------------------------------------------
     * Precompute strides in bytes
     *   stride_j = n * 8
     *   stride_i = n * n * 8
     * ------------------------------------------------------------ */
    movq    %r12, %rax
    imulq   %r12, %rax            /* rax = n * n */
    shlq    $3, %rax              /* rax = n * n * 8 */
    movq    %rax, %rbp            /* rbp = stride_i (callee-saved, reuse) */

    movq    %r12, %rax
    shlq    $3, %rax              /* rax = n * 8 */
    movq    %rax, %rbx            /* rbx = stride_j (callee-saved, reuse) */

    /* Load vector constants */
    vmovapd .LC_0125(%rip), %ymm7     /* ymm7 = 0.125 */
    vmovapd .LC_025(%rip),  %ymm8     /* ymm8 = 0.25 */

    /* Phase counter: 2 * tsteps (A->B and B->A per tstep) */
    leaq    (%r15,%r15), %r15         /* r15 = 2 * tsteps */

    /* Precompute loop limits */
    movq    %r12, %rax
    subq    $2, %rax                  /* rax = n-2 */
    movq    %rax, %r12                /* r12 = n-2 (limit for i,j,k) */
    subq    $3, %rax                  /* rax = n-5 */
    movq    %rax, %r11                /* r11 = n-5 (vector loop limit) */

.phase_loop:
    /* ------------------------------------------------------------
     * i loop: i = 1 .. n-2
     * ------------------------------------------------------------ */
    movq    $1, %r8                   /* r8 = i */
.i_loop:
    cmpq    %r12, %r8
    jg      .i_loop_end

    /* base_i_src = src + i * stride_i */
    movq    %r13, %rax
    movq    %r8, %rcx
    imulq   %rbp, %rcx                /* rcx = i * stride_i */
    addq    %rcx, %rax                /* rax = base_i_src */

    /* base_i_dst = dst + i * stride_i */
    movq    %r14, %rdx
    addq    %rcx, %rdx                /* rdx = base_i_dst */

    /* Save base_i_dst on stack for use in j loop */
    pushq   %rdx

    /* ------------------------------------------------------------
     * j loop: j = 1 .. n-2
     * ------------------------------------------------------------ */
    movq    $1, %r9                   /* r9 = j */
.j_loop:
    cmpq    %r12, %r9
    jg      .j_loop_end

    /* Save phase counter and n-5 (will be overwritten) */
    pushq   %r15                      /* save phase counter */
    pushq   %r11                      /* save n-5 */

    /* ------------------------------------------------------------
     * Compute row pointers for current (i,j)
     *   row_i_j     = base_i + j * stride_j
     *   row_i_jm1   = row_i_j - stride_j
     *   row_i_jp1   = row_i_j + stride_j
     *   row_im1_j   = row_i_j - stride_i
     *   row_ip1_j   = row_i_j + stride_i
     *   dst_row     = base_i_dst + j * stride_j
     * ------------------------------------------------------------ */
    movq    %rax, %rsi                /* base_i_src */
    movq    %r9, %rcx
    imulq   %rbx, %rcx                /* rcx = j * stride_j */
    addq    %rcx, %rsi                /* rsi = row_i_j_src */

    leaq    (%rsi, %rbx), %r10        /* r10 = row_i_jp1_src */
    movq    %rsi, %rdi
    subq    %rbx, %rdi                /* rdi = row_i_jm1_src */
    leaq    (%rsi, %rbp), %r15        /* r15 = row_ip1_j_src */
    movq    %rsi, %r11
    subq    %rbp, %r11                /* r11 = row_im1_j_src */

    /* Load base_i_dst from stack (16 bytes above current rsp due to two pushes) */
    movq    16(%rsp), %rdx
    leaq    (%rdx, %rcx), %rcx        /* rcx = dst_row */

    /* ------------------------------------------------------------
     * Vectorized k loop (step 4): k = 1 .. n-5
     * ------------------------------------------------------------ */
    movq    $1, %rdx                  /* rdx = k */
.vec_loop:
    cmpq    (%rsp), %rdx              /* compare with n-5 (at top of stack) */
    jg      .vec_loop_end

    /* Load 7 vectors (unaligned, 4 doubles each) */
    vmovupd (%rsi, %rdx, 8), %ymm0    /* center */
    vmovupd -8(%rsi, %rdx, 8), %ymm1  /* k-1 */
    vmovupd 8(%rsi, %rdx, 8), %ymm2   /* k+1 */
    vmovupd (%rdi, %rdx, 8), %ymm3    /* j-1 */
    vmovupd (%r10, %rdx, 8), %ymm4    /* j+1 */
    vmovupd (%r11, %rdx, 8), %ymm5    /* i-1 */
    vmovupd (%r15, %rdx, 8), %ymm6    /* i+1 */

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
    /* ------------------------------------------------------------
     * Scalar cleanup loop: k = vec_end .. n-2
     * ------------------------------------------------------------ */
.scalar_loop:
    cmpq    %r12, %rdx                /* compare with n-2 */
    jg      .scalar_loop_end

    /* Load 7 doubles */
    movsd   (%rsi, %rdx, 8), %xmm0    /* center */
    movsd   -8(%rsi, %rdx, 8), %xmm1  /* k-1 */
    movsd   8(%rsi, %rdx, 8), %xmm2   /* k+1 */
    movsd   (%rdi, %rdx, 8), %xmm3    /* j-1 */
    movsd   (%r10, %rdx, 8), %xmm4    /* j+1 */
    movsd   (%r11, %rdx, 8), %xmm5    /* i-1 */
    movsd   (%r15, %rdx, 8), %xmm6    /* i+1 */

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
    /* Restore n-5 and phase counter */
    popq    %r11                      /* restore n-5 */
    popq    %r15                      /* restore phase counter */

    /* Next j */
    incq    %r9
    jmp     .j_loop

.j_loop_end:
    /* Restore base_i_dst (clean up stack) */
    popq    %rdx

    /* Next i */
    incq    %r8
    jmp     .i_loop

.i_loop_end:
    /* ------------------------------------------------------------
     * Swap src and dst for next phase
     * ------------------------------------------------------------ */
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

    /* Decrement phase counter */
    decq    %r15
    jnz     .phase_loop

    /* ------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------ */
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
