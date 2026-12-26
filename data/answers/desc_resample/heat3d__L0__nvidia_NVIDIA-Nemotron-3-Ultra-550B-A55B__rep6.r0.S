/* 3D Heat Diffusion Kernel (heat3d)
 * Optimized with AVX2 vectorization (4 doubles per iteration)
 * Compatible with GNU Assembler (AT&T syntax), x86-64 Linux, System V ABI
 */

.section .rodata.cst32,"aM",@progbits,32
.align 32
c_0p125:
    .double 0.125, 0.125, 0.125, 0.125
c_0p25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp             /* 48 (pushes) + 64 = 112, 16-byte aligned */

    /* Load constants into YMM registers */
    vmovapd c_0p125(%rip), %ymm0      /* 0.125 */
    vmovapd c_0p25(%rip), %ymm1       /* 0.25 */

    /* Arguments (System V ABI):
     * %rdi = tsteps (long)
     * %rsi = n      (long)
     * %rdx = A      (double*)
     * %rcx = B      (double*)
     */

    /* Early exit if tsteps == 0 */
    testq   %rdi, %rdi
    jz      .L_done

    /* Precompute invariants */
    movq    %rsi, %rbp            /* %rbp = n */
    shlq    $3, %rbp              /* %rbp = row_stride = n * 8 */

    movq    %rsi, %r12
    imulq   %rsi, %r12            /* %r12 = n * n */
    shlq    $3, %r12              /* %r12 = plane_stride = n * n * 8 */

    movq    %rdx, %r13            /* %r13 = src_base (A) */
    movq    %rcx, %r14            /* %r14 = dst_base (B) */

    movq    %rsi, %r15
    subq    $2, %r15
    shlq    $3, %r15              /* %r15 = max_k_off = (n-2) * 8 */

    movq    %rsi, 24(%rsp)        /* n_minus_1 = n */
    decq    24(%rsp)              /* n_minus_1 = n - 1 */

    movq    %r15, %rax
    subq    $24, %rax             /* vec_limit = max_k_off - 24 */
    movq    %rax, 16(%rsp)        /* Store vec_limit */

.L_tstep_loop:
    /* ============================================================
     * PHASE 1: Update B from A (src=%r13, dst=%r14)
     * ============================================================ */
    /* Initialize plane pointers for i=1 */
    movq    %r13, 32(%rsp)                /* p_im1 = src_base + 0 * plane_stride */
    leaq    (%r13,%r12), %rax
    movq    %rax, 40(%rsp)                /* p_i   = src_base + 1 * plane_stride */
    leaq    (%r13,%r12,2), %rax
    movq    %rax, 48(%rsp)                /* p_ip1 = src_base + 2 * plane_stride */
    leaq    (%r14,%r12), %rax
    movq    %rax, 56(%rsp)                /* p_dst = dst_base + 1 * plane_stride */

    movq    $1, %rbx                      /* i = 1 */
.L_i_loop1:
    /* Load plane pointers for current i */
    movq    32(%rsp), %rax                /* p_im1 */
    movq    40(%rsp), %rcx                /* p_i */
    movq    48(%rsp), %rdx                /* p_ip1 */
    movq    56(%rsp), %r10                /* p_dst (temp) */

    /* Initialize row pointers for j=1 */
    movq    %rcx, 0(%rsp)                 /* row_jm1 = p_i + 0*row_stride */
    leaq    (%rcx,%rbp), %r10             /* row_center = p_i + 1*row_stride */
    leaq    (%rcx,%rbp,2), %rdx           /* row_jp1 = p_i + 2*row_stride */
    movq    %rdx, 8(%rsp)
    addq    %rbp, %rax                    /* row_im1 = p_im1 + 1*row_stride */
    movq    48(%rsp), %rdx                /* reload p_ip1 */
    leaq    (%rdx,%rbp), %rcx             /* row_ip1 = p_ip1 + 1*row_stride */
    movq    56(%rsp), %rdx                /* p_dst */
    leaq    (%rdx,%rbp), %r11             /* row_dst = p_dst + 1*row_stride */

    movq    $1, %r8                       /* j = 1 */
.L_j_loop1:
    /* Vectorized k-loop */
    movq    $8, %r9                       /* k_off = 8 (k=1) */
.L_k_vec_loop1:
    cmpq    16(%rsp), %r9                 /* vec_limit */
    jg      .L_k_vec_done1

    vmovupd (%r10,%r9), %ymm2             /* center */
    vmovupd -8(%r10,%r9), %ymm3           /* k-1 */
    vmovupd 8(%r10,%r9), %ymm4            /* k+1 */
    vaddpd  %ymm4, %ymm3, %ymm3

    movq    0(%rsp), %rdx
    vmovupd (%rdx,%r9), %ymm4             /* j-1 */
    vaddpd  %ymm4, %ymm3, %ymm3

    movq    8(%rsp), %rdx
    vmovupd (%rdx,%r9), %ymm4             /* j+1 */
    vaddpd  %ymm4, %ymm3, %ymm3

    vmovupd (%rax,%r9), %ymm4             /* i-1 */
    vaddpd  %ymm4, %ymm3, %ymm3

    vmovupd (%rcx,%r9), %ymm4             /* i+1 */
    vaddpd  %ymm4, %ymm3, %ymm3

    vmulpd  %ymm0, %ymm3, %ymm3           /* *0.125 */
    vmulpd  %ymm1, %ymm2, %ymm2           /* *0.25 */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%r9)             /* store */

    addq    $32, %r9
    jmp     .L_k_vec_loop1
.L_k_vec_done1:

    /* Scalar remainder k-loop */
.L_k_scalar_loop1:
    cmpq    %r15, %r9                     /* max_k_off */
    jg      .L_k_scalar_done1

    vmovsd  (%r10,%r9), %xmm2
    vmovsd  -8(%r10,%r9), %xmm3
    vaddsd  8(%r10,%r9), %xmm3, %xmm3

    movq    0(%rsp), %rdx
    vaddsd  (%rdx,%r9), %xmm3, %xmm3

    movq    8(%rsp), %rdx
    vaddsd  (%rdx,%r9), %xmm3, %xmm3

    vaddsd  (%rax,%r9), %xmm3, %xmm3
    vaddsd  (%rcx,%r9), %xmm3, %xmm3

    vmulsd  %xmm0, %xmm3, %xmm3           /* *0.125 (low 64 bits) */
    vmulsd  %xmm1, %xmm2, %xmm2           /* *0.25  (low 64 bits) */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r9)

    addq    $8, %r9
    jmp     .L_k_scalar_loop1
.L_k_scalar_done1:

    /* Advance row pointers for next j */
    addq    %rbp, 0(%rsp)                 /* row_jm1 */
    addq    %rbp, 8(%rsp)                 /* row_jp1 */
    addq    %rbp, %r10                    /* row_center */
    addq    %rbp, %rax                    /* row_im1 */
    addq    %rbp, %rcx                    /* row_ip1 */
    addq    %rbp, %r11                    /* row_dst */

    incq    %r8
    cmpq    24(%rsp), %r8                 /* n_minus_1 */
    jl      .L_j_loop1

    /* Advance plane pointers for next i */
    addq    %r12, 32(%rsp)                /* p_im1 */
    addq    %r12, 40(%rsp)                /* p_i */
    addq    %r12, 48(%rsp)                /* p_ip1 */
    addq    %r12, 56(%rsp)                /* p_dst */

    incq    %rbx
    cmpq    24(%rsp), %rbx                /* n_minus_1 */
    jl      .L_i_loop1

    /* ============================================================
     * PHASE 2: Update A from B (swap src/dst)
     * ============================================================ */
    xchgq   %r13, %r14                    /* Swap src_base and dst_base */

    /* Initialize plane pointers for i=1 (swapped) */
    movq    %r13, 32(%rsp)                /* p_im1 = src_base + 0 * plane_stride */
    leaq    (%r13,%r12), %rax
    movq    %rax, 40(%rsp)                /* p_i   = src_base + 1 * plane_stride */
    leaq    (%r13,%r12,2), %rax
    movq    %rax, 48(%rsp)                /* p_ip1 = src_base + 2 * plane_stride */
    leaq    (%r14,%r12), %rax
    movq    %rax, 56(%rsp)                /* p_dst = dst_base + 1 * plane_stride */

    movq    $1, %rbx                      /* i = 1 */
.L_i_loop2:
    movq    32(%rsp), %rax
    movq    40(%rsp), %rcx
    movq    48(%rsp), %rdx
    movq    56(%rsp), %r10

    movq    %rcx, 0(%rsp)
    leaq    (%rcx,%rbp), %r10
    leaq    (%rcx,%rbp,2), %rdx
    movq    %rdx, 8(%rsp)
    addq    %rbp, %rax
    movq    48(%rsp), %rdx
    leaq    (%rdx,%rbp), %rcx
    movq    56(%rsp), %rdx
    leaq    (%rdx,%rbp), %r11

    movq    $1, %r8
.L_j_loop2:
    movq    $8, %r9
.L_k_vec_loop2:
    cmpq    16(%rsp), %r9
    jg      .L_k_vec_done2

    vmovupd (%r10,%r9), %ymm2
    vmovupd -8(%r10,%r9), %ymm3
    vmovupd 8(%r10,%r9), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    movq    0(%rsp), %rdx
    vmovupd (%rdx,%r9), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    movq    8(%rsp), %rdx
    vmovupd (%rdx,%r9), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    vmovupd (%rax,%r9), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    vmovupd (%rcx,%r9), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%r9)

    addq    $32, %r9
    jmp     .L_k_vec_loop2
.L_k_vec_done2:

.L_k_scalar_loop2:
    cmpq    %r15, %r9
    jg      .L_k_scalar_done2

    vmovsd  (%r10,%r9), %xmm2
    vmovsd  -8(%r10,%r9), %xmm3
    vaddsd  8(%r10,%r9), %xmm3, %xmm3

    movq    0(%rsp), %rdx
    vaddsd  (%rdx,%r9), %xmm3, %xmm3

    movq    8(%rsp), %rdx
    vaddsd  (%rdx,%r9), %xmm3, %xmm3

    vaddsd  (%rax,%r9), %xmm3, %xmm3
    vaddsd  (%rcx,%r9), %xmm3, %xmm3

    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r9)

    addq    $8, %r9
    jmp     .L_k_scalar_loop2
.L_k_scalar_done2:

    addq    %rbp, 0(%rsp)
    addq    %rbp, 8(%rsp)
    addq    %rbp, %r10
    addq    %rbp, %rax
    addq    %rbp, %rcx
    addq    %rbp, %r11

    incq    %r8
    cmpq    24(%rsp), %r8
    jl      .L_j_loop2

    addq    %r12, 32(%rsp)
    addq    %r12, 40(%rsp)
    addq    %r12, 48(%rsp)
    addq    %r12, 56(%rsp)

    incq    %rbx
    cmpq    24(%rsp), %rbx
    jl      .L_i_loop2

    /* Swap back for next tstep */
    xchgq   %r13, %r14

    decq    %rdi
    jnz     .L_tstep_loop

.L_done:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
