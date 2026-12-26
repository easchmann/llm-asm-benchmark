/*
 * heat3d - 3D heat equation solver with AVX2 vectorization
 * 
 * void heat3d(long tsteps, long n, double *A, double *B)
 * 
 * Implements two-pass time stepping with 7-point stencil.
 * Vectorized over k-dimension (4 doubles per AVX2 register).
 * Uses sliding window for k-1/k+1 neighbors.
 */

.section .rodata
.align 32
.LC_0_125: .quad 0x3FC0000000000000   // 0.125
.LC_m2_0:  .quad 0xC000000000000000   // -2.0
.LC_1_0:   .quad 0x3FF0000000000000   // 1.0

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* ---- Prologue: save callee-saved registers ---- */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp            /* local storage */

    /* ---- Argument copy ---- */
    movq    %rdi, %r12           /* tsteps */
    movq    %rsi, %r13           /* n */
    movq    %rdx, %r14           /* A (current src) */
    movq    %rcx, %r15           /* B (current dst) */

    /* ---- Precompute strides ---- */
    movq    %r13, %rbx
    imulq   %r13, %rbx           /* rbx = n*n */
    leaq    (%rbx,%rbx,8), %rbp  /* rbp = stride_i = n*n*8 */
    leaq    (%r13,%r13,8), %r8   /* r8 = stride_j = n*8 */
    movq    %r8, 0(%rsp)         /* LOCAL_STRIDE_J */

    /* n-2 and n-8 */
    leaq    -2(%r13), %rax
    movq    %rax, 24(%rsp)       /* LOCAL_N_MINUS_2 */
    leaq    -8(%r13), %rax
    movq    %rax, 16(%rsp)       /* LOCAL_N_MINUS_8 */

    /* ---- Broadcast constants ---- */
    vbroadcastsd .LC_0_125(%rip), %ymm8   /* 0.125 */
    vbroadcastsd .LC_m2_0(%rip),  %ymm9   /* -2.0 */
    vbroadcastsd .LC_1_0(%rip),   %ymm10  /* 1.0 */

    /* ---- Outer loop counter: 2*tsteps ---- */
    movq    %r12, %rax
    shlq    $1, %rax
    movq    %rax, 32(%rsp)       /* LOCAL_OUTER_COUNTER */

.outer_loop:
    /* ---- Delta = dst - src ---- */
    movq    %r15, %rax
    subq    %r14, %rax
    movq    %rax, 8(%rsp)        /* LOCAL_DELTA */

    /* ---- i loop initialization (i = n-2 down to 1) ---- */
    movq    %r13, %rax           /* n */
    subq    $2, %rax
    imulq   %rbp, %rax           /* (n-2)*stride_i */
    addq    %r14, %rax           /* base_i = src + (n-2)*stride_i */
    movq    %rax, %rcx
    subq    %rbp, %rcx           /* base_im1 = base_i - stride_i */
    movq    %rax, %rdx
    addq    %rbp, %rdx           /* base_ip1 = base_i + stride_i */

    movq    24(%rsp), %rsi       /* i counter = n-2 */

.i_loop:
    /* ---- j loop initialization (j = n-2 down to 1) ---- */
    movq    24(%rsp), %rdi       /* j counter = n-2 */
    imulq   0(%rsp), %rdi        /* (n-2)*stride_j */
    addq    %rdi, %rax           /* row_i = base_i + (n-2)*stride_j */
    addq    %rdi, %rcx           /* row_im1 */
    addq    %rdi, %rdx           /* row_ip1 */

    /* row_i_jm1 = row_i - stride_j, row_i_jp1 = row_i + stride_j */
    movq    %rax, %r10
    subq    0(%rsp), %r10        /* r10 = row_i_jm1 */
    movq    %rax, %r11
    addq    0(%rsp), %r11        /* r11 = row_i_jp1 */

    /* dst_row = row_i + delta */
    movq    8(%rsp), %r8
    leaq    (%rax,%r8), %r8      /* r8 = dst_row (stride_j saved in stack) */

    /* ---- Vectorized k-loop (k = 1, 5, 9, ... while k <= n-8) ---- */
    movq    $1, %r9              /* k = 1 */

    /* Initial sliding window: v_prev (k=0), v_curr (k=1), v_next (k=5) */
    vmovupd (%rax), %ymm11       /* v_prev = row_i[0..3] */
    vmovupd 8(%rax), %ymm12      /* v_curr = row_i[1..4] */
    vmovupd 40(%rax), %ymm13     /* v_next = row_i[5..8] */

.vector_k_loop:
    cmpq    16(%rsp), %r9        /* compare k with n-8 */
    jg      .vector_k_done

    /* ---- Construct kp1 = [v_curr[1], v_curr[2], v_curr[3], v_next[0]] ---- */
    vextractf128 $0, %ymm12, %xmm0   /* v_curr[0], v_curr[1] */
    vextractf128 $1, %ymm12, %xmm1   /* v_curr[2], v_curr[3] */
    vextractf128 $0, %ymm13, %xmm2   /* v_next[0], v_next[1] */
    vshufpd     $2, %xmm0, %xmm1, %xmm3   /* [v_curr[1], v_curr[2]] */
    vshufpd     $2, %xmm1, %xmm2, %xmm4   /* [v_curr[3], v_next[0]] */
    vxorpd      %ymm15, %ymm15, %ymm15
    vinsertf128 $0, %xmm3, %ymm15, %ymm15
    vinsertf128 $1, %xmm4, %ymm15, %ymm15 /* ymm15 = kp1 */

    /* km1 = v_prev (ymm11) */

    /* ---- Load other neighbors ---- */
    vmovupd (%rcx,%r9,8), %ymm0   /* im1 = row_im1[k..k+3] */
    vmovupd (%rdx,%r9,8), %ymm1   /* ip1 = row_ip1[k..k+3] */
    vmovupd (%r10,%r9,8), %ymm3   /* jm1 = row_i_jm1[k..k+3] */
    vmovupd (%r11,%r9,8), %ymm4   /* jp1 = row_i_jp1[k..k+3] */
    vmovapd %ymm12, %ymm5         /* center = v_curr */

    /* ---- Compute: tmp1 = 0.125 * (ip1 + im1 - 2*center) ---- */
    vaddpd   %ymm0, %ymm1, %ymm6
    vfmadd231pd %ymm5, %ymm9, %ymm6
    vmulpd   %ymm8, %ymm6, %ymm6

    /* ---- tmp2 = 0.125 * (jp1 + jm1 - 2*center) ---- */
    vaddpd   %ymm3, %ymm4, %ymm7
    vfmadd231pd %ymm5, %ymm9, %ymm7
    vmulpd   %ymm8, %ymm7, %ymm7

    /* ---- tmp3 = 0.125 * (kp1 + km1 - 2*center) ---- */
    vaddpd   %ymm11, %ymm15, %ymm0
    vfmadd231pd %ymm5, %ymm9, %ymm0
    vmulpd   %ymm8, %ymm0, %ymm0

    /* ---- result = tmp1 + tmp2 + tmp3 + center ---- */
    vaddpd   %ymm6, %ymm7, %ymm6
    vaddpd   %ymm0, %ymm6, %ymm6
    vaddpd   %ymm5, %ymm6, %ymm6   /* ymm6 = result */

    /* ---- Store result ---- */
    vmovupd %ymm6, (%r8,%r9,8)

    /* ---- Advance sliding window ---- */
    addq    $4, %r9               /* k += 4 */
    vmovapd %ymm12, %ymm11        /* v_prev = v_curr */
    vmovapd %ymm13, %ymm12        /* v_curr = v_next */
    vmovupd 32(%rax,%r9,8), %ymm13 /* v_next = row_i[(k+4)..(k+7)] */

    jmp     .vector_k_loop

.vector_k_done:
    /* ---- Scalar k-loop for remainder (k from current r9 to n-2) ---- */
    /* Recompute dst_row (r8) since we reused r8 for stride_j? Actually r8 holds dst_row, but we need stride_j for next j. We'll reload delta. */
    movq    8(%rsp), %r8
    leaq    (%rax,%r8), %r8       /* r8 = dst_row */

.scalar_k_loop:
    cmpq    24(%rsp), %r9         /* compare k with n-2 */
    jg      .scalar_k_done

    /* Load all 7 neighbors scalar */
    vmovsd  (%rax,%r9,8), %xmm0   /* center */
    vmovsd  (%rcx,%r9,8), %xmm1   /* im1 */
    vmovsd  (%rdx,%r9,8), %xmm2   /* ip1 */
    vmovsd  (%r10,%r9,8), %xmm3   /* jm1 */
    vmovsd  (%r11,%r9,8), %xmm4   /* jp1 */
    vmovsd  -8(%rax,%r9,8), %xmm5 /* km1 */
    vmovsd  8(%rax,%r9,8), %xmm6  /* kp1 */

    /* Constants in xmm8 (0.125), xmm9 (-2.0) */

    /* tmp1 = 0.125*(ip1+im1-2*center) */
    vaddsd  %xmm1, %xmm2, %xmm7
    vfmadd231sd %xmm0, %xmm9, %xmm7
    vmulsd  %xmm8, %xmm7, %xmm7

    /* tmp2 = 0.125*(jp1+jm1-2*center) */
    vaddsd  %xmm3, %xmm4, %xmm10
    vfmadd231sd %xmm0, %xmm9, %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10

    /* tmp3 = 0.125*(kp1+km1-2*center) */
    vaddsd  %xmm5, %xmm6, %xmm11
    vfmadd231sd %xmm0, %xmm9, %xmm11
    vmulsd  %xmm8, %xmm11, %xmm11

    /* result = tmp1+tmp2+tmp3+center */
    vaddsd  %xmm7, %xmm10, %xmm7
    vaddsd  %xmm11, %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7

    vmovsd  %xmm7, (%r8,%r9,8)

    incq    %r9
    jmp     .scalar_k_loop

.scalar_k_done:
    /* ---- End of j iteration: decrement row pointers by stride_j ---- */
    subq    0(%rsp), %rax
    subq    0(%rsp), %rcx
    subq    0(%rsp), %rdx
    decq    %rdi
    jnz     .j_loop

    /* ---- End of i iteration: update base pointers for next i (i-1) ---- */
    movq    %rcx, %r9             /* temp = old base_im1 */
    subq    %rbp, %rcx            /* new base_im1 = old base_im1 - stride_i */
    movq    %rax, %rdx            /* new base_ip1 = old base_i */
    movq    %r9, %rax             /* new base_i = old base_im1 */

    decq    %rsi
    jnz     .i_loop

    /* ---- Swap src/dst for next pass ---- */
    xchgq   %r14, %r15

    /* ---- Decrement outer loop counter ---- */
    movq    32(%rsp), %rax
    decq    %rax
    movq    %rax, 32(%rsp)
    jnz     .outer_loop

    /* ---- Epilogue ---- */
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
