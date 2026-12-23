/* jacobi2d.S - AVX2 implementation of 2D Jacobi iteration */
.file   "jacobi2d.S"
.text
.section .rodata
.align 8
c_0_2:
    .double 0.2

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers, move args to dedicated
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* r12 = tsteps, r13 = n, r14 = A, r15 = B */
    movq    %rdi, %r12        /* tsteps */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* B */

    /* row_stride = n * 8 (bytes per row) -> rbp */
    leaq    (%r13,%r13,3), %rbp   /* rbp = n*4 */
    salq    $1, %rbp                /* rbp = n*8 */

    /* Load constant 0.2 into xmm0 (low 64 bits) and broadcast to ymm0 */
    vmovsd  c_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* If tsteps == 0, nothing to do (though spec says tsteps >= 1) */
    testq   %r12, %r12
    je      .L_done

.L_t_loop:
    /* ============================================================
     * Phase 1: B <- A   (interior points only)
     * ============================================================ */
    /* Row loop: i = 1 .. n-2  (rbx = i) */
    movq    $1, %rbx            /* i = 1 */
    movq    %r13, %r8
    decq    %r8                 /* r8 = n-1 (exclusive upper bound for i) */

.L_i_loop_phase1:
    /* Compute row pointers for current i (rbx) */
    /* A_i   = A + i * row_stride */
    /* A_up  = A_i - row_stride */
    /* A_down= A_i + row_stride */
    /* B_i   = B + i * row_stride */
    imulq   %rbp, %rbx, %r10    /* r10 = i * row_stride */
    leaq    (%r14,%r10), %r10   /* r10 = A_i */
    leaq    (%r15,%rbx,8), %r11 /* r11 = B_i (will multiply by row_stride later) */
    /* Actually B_i = B + i * row_stride, same as A_i but with B base */
    leaq    (%r15,%r10), %r11   /* r11 = B + i*row_stride? Wait: r10 = A_i = A + i*row_stride. Need B_i = B + i*row_stride. */
    /* Better: compute B_i separately */
    movq    %r10, %r8
    subq    %r14, %r8           /* r8 = i*row_stride */
    leaq    (%r15,%r8), %r11    /* r11 = B_i */

    leaq    -8(%r10), %r8       /* r8 = A_up (A_i - row_stride) */
    subq    %rbp, %r8
    leaq    (%r10,%rbp), %r9    /* r9 = A_down (A_i + row_stride) */

    /* Inner column loop: j = 1 .. n-2 */
    /* Vectorized loop: j = 1, 5, 9, ... while j <= n-5 (i.e. j < n-4) */
    movq    $1, %rdx            /* j = 1 */
    movq    %r13, %rsi
    subq    $4, %rsi            /* rsi = n-4 (exclusive upper bound for vector loop) */

.L_vec_j_loop_phase1:
    cmpq    %rsi, %rdx
    jae     .L_scalar_j_loop_phase1

    /* Byte offset = j * 8 */
    leaq    (%rdx,%rdx,3), %rax     /* rax = j*4 */
    salq    $1, %rax                /* rax = j*8 */

    /* Load 5 vectors (unaligned) */
    vmovupd (%r10,%rax), %ymm1      /* center: A_i[j:j+3] */
    vmovupd -8(%r10,%rax), %ymm2    /* left:   A_i[j-1:j+2] */
    vmovupd 8(%r10,%rax), %ymm3     /* right:  A_i[j+1:j+4] */
    vmovupd (%r8,%rax), %ymm4       /* up:     A_up[j:j+3] */
    vmovupd (%r9,%rax), %ymm5       /* down:   A_down[j:j+3] */

    /* Sum: ymm6 = center + left + right + up + down */
    vmovapd %ymm1, %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    /* Scale by 0.2 */
    vmulpd  %ymm0, %ymm6, %ymm6

    /* Store to B_i */
    vmovupd %ymm6, (%r11,%rax)

    /* j += 4 */
    addq    $4, %rdx
    jmp     .L_vec_j_loop_phase1

.L_scalar_j_loop_phase1:
    /* Scalar cleanup: j from current rdx to n-2 (exclusive upper bound n-1) */
    movq    %r13, %rsi
    decq    %rsi                /* rsi = n-1 */
    cmpq    %rsi, %rdx
    jae     .L_next_row_phase1

.L_scalar_iter_phase1:
    /* Byte offset = j * 8 */
    leaq    (%rdx,%rdx,3), %rax
    salq    $1, %rax

    /* Load five scalars */
    vmovsd  (%r10,%rax), %xmm1      /* center */
    vmovsd  -8(%r10,%rax), %xmm2    /* left */
    vmovsd  8(%r10,%rax), %xmm3     /* right */
    vmovsd  (%r8,%rax), %xmm4       /* up */
    vmovsd  (%r9,%rax), %xmm5       /* down */

    /* Sum */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    /* Scale by 0.2 (xmm0 low 64 bits holds 0.2) */
    vmulsd  %xmm0, %xmm1, %xmm1

    /* Store */
    vmovsd  %xmm1, (%r11,%rax)

    incq    %rdx
    cmpq    %rsi, %rdx
    jb      .L_scalar_iter_phase1

.L_next_row_phase1:
    incq    %rbx
    cmpq    %r8, %rbx         /* r8 = n-1 */
    jb      .L_i_loop_phase1

    /* ============================================================
     * Phase 2: A <- B   (swap roles of A and B)
     * ============================================================ */
    movq    $1, %rbx            /* i = 1 */
    movq    %r13, %r8
    decq    %r8                 /* r8 = n-1 */

.L_i_loop_phase2:
    /* Compute row pointers for current i (rbx) using B as source, A as dest */
    imulq   %rbp, %rbx, %r10    /* r10 = i * row_stride */
    leaq    (%r15,%r10), %r10   /* r10 = B_i */
    movq    %r10, %r11
    subq    %r15, %r11          /* r11 = i*row_stride */
    leaq    (%r14,%r11), %r11   /* r11 = A_i */

    leaq    -8(%r10), %r8       /* r8 = B_up */
    subq    %rbp, %r8
    leaq    (%r10,%rbp), %r9    /* r9 = B_down */

    /* Inner column loop */
    movq    $1, %rdx            /* j = 1 */
    movq    %r13, %rsi
    subq    $4, %rsi            /* rsi = n-4 */

.L_vec_j_loop_phase2:
    cmpq    %rsi, %rdx
    jae     .L_scalar_j_loop_phase2

    leaq    (%rdx,%rdx,3), %rax
    salq    $1, %rax

    vmovupd (%r10,%rax), %ymm1      /* center: B_i */
    vmovupd -8(%r10,%rax), %ymm2    /* left */
    vmovupd 8(%r10,%rax), %ymm3     /* right */
    vmovupd (%r8,%rax), %ymm4       /* up */
    vmovupd (%r9,%rax), %ymm5       /* down */

    vmovapd %ymm1, %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmulpd  %ymm0, %ymm6, %ymm6

    vmovupd %ymm6, (%r11,%rax)

    addq    $4, %rdx
    jmp     .L_vec_j_loop_phase2

.L_scalar_j_loop_phase2:
    movq    %r13, %rsi
    decq    %rsi                /* rsi = n-1 */
    cmpq    %rsi, %rdx
    jae     .L_next_row_phase2

.L_scalar_iter_phase2:
    leaq    (%rdx,%rdx,3), %rax
    salq    $1, %rax

    vmovsd  (%r10,%rax), %xmm1
    vmovsd  -8(%r10,%rax), %xmm2
    vmovsd  8(%r10,%rax), %xmm3
    vmovsd  (%r8,%rax), %xmm4
    vmovsd  (%r9,%rax), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r11,%rax)

    incq    %rdx
    cmpq    %rsi, %rdx
    jb      .L_scalar_iter_phase2

.L_next_row_phase2:
    incq    %rbx
    cmpq    %r8, %rbx
    jb      .L_i_loop_phase2

    /* Decrement tsteps and loop */
    decq    %r12
    jne     .L_t_loop

.L_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
