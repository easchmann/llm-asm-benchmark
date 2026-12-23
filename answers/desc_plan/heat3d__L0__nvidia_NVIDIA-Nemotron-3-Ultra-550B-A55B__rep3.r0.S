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
    movq    %rdx, %r14           /* A */
    movq    %rcx, %r15           /* B */

    /* ---- Precompute strides ---- */
    movq    %r13, %rbx
    imulq   %r13, %rbx           /* rbx = n*n */
    leaq    (%rbx,%rbx,8), %r8   /* r8 = stride_i = n*n*8 */
    leaq    (%r13,%r13,8), %r9   /* r9 = stride_j = n*8 */

    /* ---- Broadcast constants ---- */
    vbroadcastsd .LC_0_125(%rip), %ymm8   /* 0.125 */
    vbroadcastsd .LC_m2_0(%rip),  %ymm9   /* -2.0 */
    vbroadcastsd .LC_1_0(%rip),   %ymm10  /* 1.0 */

    /* ---- Store n-8 for vector loop bound ---- */
    movq    %r13, %rax
    subq    $8, %rax
    movq    %rax, 0(%rsp)        /* LOCAL_N_MINUS_8 */

    /* ---- Pass pointer setup: pass 0 uses src=A, dst=B ---- */
    movq    %r14, %r10           /* r10 = src_base */
    movq    %r15, %r11           /* r11 = dst_base */

.tsteps_loop:
    /* ---- Compute delta = dst_base - src_base ---- */
    movq    %r11, %rax
    subq    %r10, %rax
    movq    %rax, 8(%rsp)        /* LOCAL_DELTA */

    /* ---- Initialize row pointers for i = n-2, j = n-2 ---- */
    /* row_i   = src + (n-2)*stride_i + (n-2)*stride_j */
    /* row_im1 = src + (n-3)*stride_i + (n-2)*stride_j */
    /* row_ip1 = src + (n-1)*stride_i + (n-2)*stride_j */
    movq    %r13, %rax           /* n */
    subq    $2, %rax
    imulq   %r8, %rax            /* (n-2)*stride_i */
    movq    %r13, %rcx
    subq    $3, %rcx
    imulq   %r8, %rcx            /* (n-3)*stride_i */
    movq    %r13, %rdx
    subq    $1, %rdx
    imulq   %r8, %rdx            /* (n-1)*stride_i */

    movq    %r13, %rsi
    subq    $2, %rsi
    imulq   %r9, %rsi            /* (n-2)*stride_j */
    addq    %rsi, %rax
    addq    %rsi, %rcx
    addq    %rsi, %rdx

    addq    %r10, %rax           /* row_i */
    addq    %r10, %rcx           /* row_im1 */
    addq    %r10, %rdx           /* row_ip1 */

    movq    %r13, %rbp
    subq    $2, %rbp             /* i counter = n-2 */

.i_loop:
    /* ---- j loop initialization ---- */
    movq    %r13, %rsi
    subq    $2, %rsi             /* j counter = n-2 */

    /* Save tsteps and n for use as jp1/jm1 bases */
    movq    %r12, 16(%rsp)       /* save tsteps */
    movq    %r13, 24(%rsp)       /* save n */

.j_loop:
    /* Compute row_i_jp1 = row_i + stride_j, row_i_jm1 = row_i - stride_j */
    leaq    (%rax,%r9), %r12     /* r12 = row_i_jp1 */
    movq    %rax, %r13
    subq    %r9, %r13            /* r13 = row_i_jm1 */

    /* Compute dst_row_i = row_i + delta */
    movq    %rax, %r11
    addq    8(%rsp), %r11        /* r11 = dst_row_i */

    /* ---- Vectorized k-loop ---- */
    movq    $1, %rdi             /* k = 1 */

    /* Load initial sliding window: v_prev (k=0), v_curr (k=1), v_next (k=5) */
    vmovupd (%rax), %ymm11       /* v_prev = row_i[0..3] */
    vmovupd 8(%rax), %ymm12      /* v_curr = row_i[1..4] */
    vmovupd 40(%rax), %ymm13     /* v_next = row_i[5..8] */

.vector_k_loop:
    cmpq    0(%rsp), %rdi        /* compare k with n-8 */
    jg      .vector_k_done

    /* ---- Construct km1 = [v_prev[3], v_curr[0], v_curr[1], v_curr[2]] ---- */
    vextractf128 $1, %ymm11, %xmm0        /* xmm0 = v_prev[2], v_prev[3] */
    vextractf128 $0, %ymm12, %xmm1        /* xmm1 = v_curr[0], v_curr[1] */
    vshufpd     $1, %xmm0, %xmm1, %xmm2   /* xmm2 = [v_prev[3], v_curr[0]] */
    vextractf128 $0, %ymm12, %xmm3        /* xmm3 = v_curr[0], v_curr[1] */
    vextractf128 $1, %ymm12, %xmm4        /* xmm4 = v_curr[2], v_curr[3] */
    vshufpd     $1, %xmm3, %xmm4, %xmm5   /* xmm5 = [v_curr[1], v_curr[2]] */
    vxorpd      %ymm14, %ymm14, %ymm14
    vinsertf128 $0, %xmm2, %ymm14, %ymm14
    vinsertf128 $1, %xmm5, %ymm14, %ymm14 /* ymm14 = km1 */

    /* ---- Construct kp1 = [v_curr[1], v_curr[2], v_curr[3], v_next[0]] ---- */
    vextractf128 $0, %ymm12, %xmm0        /* v_curr[0], v_curr[1] */
    vextractf128 $1, %ymm12, %xmm1        /* v_curr[2], v_curr[3] */
    vshufpd     $1, %xmm0, %xmm1, %xmm2   /* [v_curr[1], v_curr[2]] */
    vextractf128 $1, %ymm12, %xmm3        /* v_curr[2], v_curr[3] */
    vextractf128 $0, %ymm13, %xmm4        /* v_next[0], v_next[1] */
    vshufpd     $1, %xmm3, %xmm4, %xmm5   /* [v_curr[3], v_next[0]] */
    vxorpd      %ymm15, %ymm15, %ymm15
    vinsertf128 $0, %xmm2, %ymm15, %ymm15
    vinsertf128 $1, %xmm5, %ymm15, %ymm15 /* ymm15 = kp1 */

    /* ---- Load other neighbors ---- */
    vmovupd (%rcx,%rdi,8), %ymm0   /* im1 = row_im1[k..k+3] */
    vmovupd (%rdx,%rdi,8), %ymm1   /* ip1 = row_ip1[k..k+3] */
    vmovupd (%r12,%rdi,8), %ymm3   /* jp1 = row_i_jp1[k..k+3] */
    vmovupd (%r13,%rdi,8), %ymm4   /* jm1 = row_i_jm1[k..k+3] */
    vmovapd %ymm12, %ymm5          /* center = v_curr */

    /* ---- Compute: tmp1 = 0.125 * (ip1 + im1 - 2*center) ---- */
    vaddpd   %ymm0, %ymm1, %ymm6   /* tmp1 = ip1 + im1 */
    vfmadd231pd %ymm5, %ymm9, %ymm6 /* tmp1 = -2*center + tmp1 */
    vmulpd   %ymm8, %ymm6, %ymm6   /* tmp1 *= 0.125 */

    /* ---- tmp2 = 0.125 * (jp1 + jm1 - 2*center) ---- */
    vaddpd   %ymm3, %ymm4, %ymm7   /* tmp2 = jp1 + jm1 */
    vfmadd231pd %ymm5, %ymm9, %ymm7 /* tmp2 = -2*center + tmp2 */
    vmulpd   %ymm8, %ymm7, %ymm7   /* tmp2 *= 0.125 */

    /* ---- tmp3 = 0.125 * (kp1 + km1 - 2*center) ---- */
    vaddpd   %ymm14, %ymm15, %ymm0 /* tmp3 = km1 + kp1 */
    vfmadd231pd %ymm5, %ymm9, %ymm0 /* tmp3 = -2*center + tmp3 */
    vmulpd   %ymm8, %ymm0, %ymm0   /* tmp3 *= 0.125 */

    /* ---- result = tmp1 + tmp2 + tmp3 + center ---- */
    vaddpd   %ymm6, %ymm7, %ymm6
    vaddpd   %ymm0, %ymm6, %ymm6
    vaddpd   %ymm5, %ymm6, %ymm6   /* ymm6 = result */

    /* ---- Store result ---- */
    vmovupd %ymm6, (%r11,%rdi,8)

    /* ---- Advance sliding window ---- */
    addq    $4, %rdi               /* k += 4 */
    vmovapd %ymm12, %ymm11         /* v_prev = v_curr */
    vmovapd %ymm13, %ymm12         /* v_curr = v_next */
    vmovupd 32(%rax,%rdi,8), %ymm13 /* v_next = row_i[(k+4)..(k+7)] */

    jmp     .vector_k_loop

.vector_k_done:
    /* ---- Restore tsteps and n ---- */
    movq    16(%rsp), %r12
    movq    24(%rsp), %r13

    /* ---- Scalar k-loop for remainder ---- */
    /* k runs from current %rdi to n-2 */
.scalar_k_loop:
    cmpq    %r13, %rdi
    subq    $2, %r13               /* n-2 in r13 temporarily? Better use saved n. */
    /* We have n in 24(%rsp) but we restored to r13. Let's use r13 directly. */
    /* Actually r13 is n. n-2 = r13-2. */
    leaq    -2(%r13), %rax
    cmpq    %rax, %rdi
    jg      .scalar_k_done

    /* Load all 7 neighbors scalar */
    vmovsd  (%rax,%rdi,8), %xmm0   /* center */
    vmovsd  (%rcx,%rdi,8), %xmm1   /* im1 */
    vmovsd  (%rdx,%rdi,8), %xmm2   /* ip1 */
    vmovsd  (%r12,%rdi,8), %xmm3   /* jp1 */
    vmovsd  (%r13,%rdi,8), %xmm4   /* jm1 */

    /* km1 and kp1 from memory */
    vmovsd  -8(%rax,%rdi,8), %xmm5 /* km1 */
    vmovsd  8(%rax,%rdi,8), %xmm6  /* kp1 */

    /* Compute scalar using xmm */
    vaddsd  %xmm1, %xmm2, %xmm7    /* ip1+im1 */
    vmulsd  %xmm9, %xmm0, %xmm8    /* -2*center */
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm8, %xmm7, %xmm7    /* tmp1 */

    vaddsd  %xmm3, %xmm4, %xmm8    /* jp1+jm1 */
    vfmadd231sd %xmm0, %xmm9, %xmm8 /* tmp2 = -2*center + ... */
    vmulsd  %xmm8, %xmm8, %xmm8    /* tmp2 *= 0.125? Wait, need 0.125 factor. */
    /* Let's redo scalar carefully with constants in xmm. */
    /* We have constants in ymm8,9,10. Use xmm8,9,10. */
    /* Better: use the same sequence as vector but scalar. */
    /* tmp1 = 0.125*(ip1+im1-2*center) */
    vaddsd  %xmm1, %xmm2, %xmm7
    vfmadd231sd %xmm0, %xmm9, %xmm7
    vmulsd  %xmm8, %xmm7, %xmm7

    vaddsd  %xmm3, %xmm4, %xmm8
    vfmadd231sd %xmm0, %xmm9, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8

    vaddsd  %xmm5, %xmm6, %xmm9
    vfmadd231sd %xmm0, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9

    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7

    vmovsd  %xmm7, (%r11,%rdi,8)

    incq    %rdi
    jmp     .scalar_k_loop

.scalar_k_done:
    /* ---- End of j iteration: decrement row pointers by stride_j ---- */
    subq    %r9, %rax
    subq    %r9, %rcx
    subq    %r9, %rdx
    decq    %rsi
    jnz     .j_loop

    /* ---- End of i iteration: update row pointers for next i ---- */
    /* new_row_i = old_row_im1 */
    /* new_row_ip1 = old_row_i */
    /* new_row_im1 = old_row_im1 - stride_i */
    movq    %rcx, %rdi             /* temp = old_row_im1 */
    subq    %r8, %rcx              /* rcx = new_row_im1 */
    movq    %rax, %rdx             /* rdx = new_row_ip1 (old_row_i) */
    movq    %rdi, %rax             /* rax = new_row_i (old_row_im1) */

    decq    %rbp
    jnz     .i_loop

    /* ---- Swap src/dst for next pass ---- */
    /* Pass 0: src=A(dst=B), Pass 1: src=B(dst=A) */
    /* We have src_base in %r10, dst_base in %r11 originally. */
    /* After pass 0, we need src=B, dst=A. */
    /* We can swap r10 and r11. */
    xchgq   %r10, %r11

    /* ---- Decrement tsteps and loop ---- */
    decq    %r12
    jnz     .tsteps_loop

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
