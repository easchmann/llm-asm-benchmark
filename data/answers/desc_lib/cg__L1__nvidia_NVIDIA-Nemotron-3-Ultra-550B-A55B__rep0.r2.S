.section .text
.globl cg
.type cg, @function
cg:
    /* Prologue: save callee-saved registers and set up stack frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $200, %rsp                /* 200 bytes for local variables (16-byte aligned) */

    /* Save arguments (System V: rdi, rsi, rdx, rcx, r8, r9, then stack) */
    movq    %rdi, -8(%rbp)            /* nx */
    movq    %rsi, -16(%rbp)           /* ny */
    movq    %rdx, -24(%rbp)           /* nz */
    movq    %rcx, -32(%rbp)           /* iters */
    movq    %r8,  -40(%rbp)           /* b */
    movq    %r9,  -48(%rbp)           /* x */
    movq    16(%rbp), %rax            /* work (7th arg) */
    movq    %rax, -56(%rbp)

    /* Compute N = nx * ny * nz */
    movq    -8(%rbp), %rax
    imulq   -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, -64(%rbp)           /* N */

    /* plane_stride = ny * nz (elements), row_stride = nz (elements) */
    movq    -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, -72(%rbp)           /* plane_stride */
    movq    -24(%rbp), %rax
    movq    %rax, -80(%rbp)           /* row_stride */

    /* Byte strides */
    movq    -72(%rbp), %rax
    shlq    $3, %rax
    movq    %rax, -88(%rbp)           /* plane_stride_bytes */
    movq    -80(%rbp), %rax
    shlq    $3, %rax
    movq    %rax, -96(%rbp)           /* row_stride_bytes */

    /* N_bytes = N * 8 */
    movq    -64(%rbp), %rax
    shlq    $3, %rax
    movq    %rax, -104(%rbp)          /* N_bytes */

    /* Pointers: r = work, p = work + N_bytes, q = work + 2*N_bytes */
    movq    -56(%rbp), %rax           /* work */
    movq    %rax, -112(%rbp)          /* r_ptr */
    movq    -104(%rbp), %rdx          /* N_bytes */
    addq    %rdx, %rax
    movq    %rax, -120(%rbp)          /* p_ptr */
    addq    %rdx, %rax
    movq    %rax, -128(%rbp)          /* q_ptr */

    /* ========== First compute_A: A(x) -> q ========== */
    movq    -48(%rbp), %rdi           /* x */
    movq    -128(%rbp), %rsi          /* q_ptr */
    call    compute_stencil

    /* r = b - q (vectorized) */
    movq    -112(%rbp), %rdi          /* r_ptr */
    movq    -40(%rbp), %rsi           /* b */
    movq    -128(%rbp), %rdx          /* q_ptr */
    movq    -64(%rbp), %rcx           /* N */
    call    vec_sub                   /* r = b - q */

    /* p = r (copy) */
    movq    -112(%rbp), %rsi          /* r_ptr */
    movq    -120(%rbp), %rdi          /* p_ptr */
    movq    -64(%rbp), %rcx           /* N */
    call    vec_copy                  /* p = r */

    /* rr = dot(r, r) */
    movq    -112(%rbp), %rdi          /* r_ptr */
    movq    -112(%rbp), %rsi          /* r_ptr */
    movq    -64(%rbp), %rcx           /* N */
    call    vec_dot
    vmovsd  %xmm0, -136(%rbp)         /* rr */

    /* Main loop */
    movq    -32(%rbp), %rcx           /* iters */
    testq   %rcx, %rcx
    jz      .Lmain_loop_end
.Lmain_loop:
    /* compute A(p) -> q */
    movq    -120(%rbp), %rdi          /* p_ptr */
    movq    -128(%rbp), %rsi          /* q_ptr */
    call    compute_stencil

    /* pq = dot(p, q) */
    movq    -120(%rbp), %rdi          /* p_ptr */
    movq    -128(%rbp), %rsi          /* q_ptr */
    movq    -64(%rbp), %rcx           /* N */
    call    vec_dot
    vmovsd  %xmm0, -144(%rbp)         /* pq */

    /* alpha = rr / pq */
    vmovsd  -136(%rbp), %xmm0         /* rr */
    vdivsd  -144(%rbp), %xmm0, %xmm0  /* alpha */
    vmovsd  %xmm0, -152(%rbp)         /* alpha */

    /* x += alpha * p */
    movq    -48(%rbp), %rdi           /* x */
    movq    -120(%rbp), %rsi          /* p_ptr */
    vmovsd  -152(%rbp), %xmm0         /* alpha */
    movq    -64(%rbp), %rcx           /* N */
    call    vec_axpy                  /* x += alpha * p */

    /* r -= alpha * q */
    movq    -112(%rbp), %rdi          /* r_ptr */
    movq    -128(%rbp), %rsi          /* q_ptr */
    vmovsd  -152(%rbp), %xmm0         /* alpha */
    vxorpd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm0       /* -alpha */
    movq    -64(%rbp), %rcx           /* N */
    call    vec_axpy                  /* r += (-alpha) * q */

    /* rr_new = dot(r, r) */
    movq    -112(%rbp), %rdi          /* r_ptr */
    movq    -112(%rbp), %rsi          /* r_ptr */
    movq    -64(%rbp), %rcx           /* N */
    call    vec_dot
    vmovsd  %xmm0, -160(%rbp)         /* rr_new */

    /* beta = rr_new / rr */
    vmovsd  -160(%rbp), %xmm0
    vdivsd  -136(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -168(%rbp)         /* beta */

    /* p = r + beta * p */
    movq    -120(%rbp), %rdi          /* p_ptr (output) */
    movq    -112(%rbp), %rsi          /* r_ptr */
    movq    -120(%rbp), %rdx          /* p_ptr (input) */
    vmovsd  -168(%rbp), %xmm0         /* beta */
    movq    -64(%rbp), %rcx           /* N */
    call    vec_axpy2                 /* p = r + beta * p */

    /* rr = rr_new */
    vmovsd  -160(%rbp), %xmm0
    vmovsd  %xmm0, -136(%rbp)

    decq    %rcx
    jnz     .Lmain_loop
.Lmain_loop_end:

    /* Return rr in xmm0 */
    vmovsd  -136(%rbp), %xmm0

    /* Epilogue */
    addq    $200, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ========== Vectorized BLAS Kernels ========== */

.align 16
vec_sub:
    /* rdi = dest, rsi = src1, rdx = src2, rcx = N */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %r8
    shrq    $2, %r8                   /* number of 4-element vectors */
    testq   %r8, %r8
    jz      .Lvec_sub_scalar
.Lvec_sub_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %r8
    jnz     .Lvec_sub_loop
.Lvec_sub_scalar:
    andq    $3, %rcx
    jz      .Lvec_sub_done
.Lvec_sub_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lvec_sub_scalar_loop
.Lvec_sub_done:
    ret

.align 16
vec_copy:
    /* rdi = dest, rsi = src, rcx = N */
    movq    %rcx, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .Lvec_copy_scalar
.Lvec_copy_loop:
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r8
    jnz     .Lvec_copy_loop
.Lvec_copy_scalar:
    andq    $3, %rcx
    jz      .Lvec_copy_done
.Lvec_copy_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lvec_copy_scalar_loop
.Lvec_copy_done:
    ret

.align 16
vec_dot:
    /* rdi = u, rsi = v, rcx = N. Returns dot product in xmm0 */
    vxorpd  %ymm0, %ymm0, %ymm0       /* accumulator */
    movq    %rcx, %r8
    shrq    $2, %r8                   /* number of 4-element vectors */
    testq   %r8, %r8
    jz      .Lvec_dot_scalar
.Lvec_dot_loop:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %r8
    jnz     .Lvec_dot_loop
.Lvec_dot_scalar:
    andq    $3, %rcx
    jz      .Lvec_dot_hadd
.Lvec_dot_scalar_loop:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lvec_dot_scalar_loop
.Lvec_dot_hadd:
    /* horizontal add of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    ret

.align 16
vec_axpy:
    /* rdi = dest, rsi = src, xmm0 = alpha, rcx = N. dest += alpha * src */
    vmovsd  %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm0         /* ymm0 = alpha */
    movq    %rcx, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .Lvec_axpy_scalar
.Lvec_axpy_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r8
    jnz     .Lvec_axpy_loop
.Lvec_axpy_scalar:
    andq    $3, %rcx
    jz      .Lvec_axpy_done
    vmovsd  %xmm1, %xmm0              /* alpha in xmm0 */
.Lvec_axpy_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lvec_axpy_scalar_loop
.Lvec_axpy_done:
    ret

.align 16
vec_axpy2:
    /* rdi = dest, rsi = src1, rdx = src2, xmm0 = beta, rcx = N. dest = src1 + beta * src2 */
    vmovsd  %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm0         /* ymm0 = beta */
    movq    %rcx, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .Lvec_axpy2_scalar
.Lvec_axpy2_loop:
    vmovupd (%rdx), %ymm1             /* src2 */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rsi), %ymm2             /* src1 */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %r8
    jnz     .Lvec_axpy2_loop
.Lvec_axpy2_scalar:
    andq    $3, %rcx
    jz      .Lvec_axpy2_done
    vmovsd  %xmm1, %xmm0              /* beta in xmm0 */
.Lvec_axpy2_scalar_loop:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rsi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lvec_axpy2_scalar_loop
.Lvec_axpy2_done:
    ret

/* ========== Stencil Subroutine (called via call/ret) ========== */
/* Arguments (System V):
   rdi = u_ptr (input grid)
   rsi = out_ptr (output grid)
   Uses values from cg's stack frame via %rbp (callee-saved). */
.align 16
.type compute_stencil, @function
compute_stencil:
    /* Save callee-saved registers we modify */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load invariants from cg's stack frame (rbp is same) */
    movq    -8(%rbp), %r15            /* nx */
    movq    -16(%rbp), %r14           /* ny */
    movq    -24(%rbp), %r13           /* nz */
    movq    -72(%rbp), %r12           /* plane_stride (elements) */
    movq    -80(%rbp), %r11           /* row_stride (elements) */

    movq    %rdi, %r10                /* u_base */
    movq    %rsi, %r9                 /* out_base */

    xorq    %rax, %rax                /* i = 0 */
.Lstencil_loop_i:
    cmpq    %r15, %rax
    jge     .Lstencil_end_i

    /* i * plane_stride */
    movq    %rax, %rdx
    imulq   %r12, %rdx                /* i * plane_stride */

    xorq    %rcx, %rcx                /* j = 0 */
.Lstencil_loop_j:
    cmpq    %r14, %rcx
    jge     .Lstencil_end_j

    /* base_idx = i*plane_stride + j*row_stride */
    movq    %rcx, %rbx
    imulq   %r11, %rbx                /* j * row_stride */
    addq    %rdx, %rbx                /* base_idx */

    /* u_row = u_base + base_idx*8, out_row = out_base + base_idx*8 */
    leaq    (%r10,%rbx,8), %rdi       /* u_row */
    leaq    (%r9,%rbx,8), %rsi        /* out_row */

    /* Neighbor row pointers */
    /* i-1 */
    testq   %rax, %rax
    jz      .Lstencil_i0
    leaq    (%rdi), %r12
    subq    -88(%rbp), %r12           /* u_im1 = u_row - plane_stride_bytes */
    jmp     .Lstencil_i_done
.Lstencil_i0:
    xorq    %r12, %r12
.Lstencil_i_done:

    /* i+1 */
    movq    %rax, %rbx
    incq    %rbx
    cmpq    %r15, %rbx
    jge     .Lstencil_in1
    leaq    (%rdi), %r11
    addq    -88(%rbp), %r11           /* u_ip1 = u_row + plane_stride_bytes */
    jmp     .Lstencil_ip1_done
.Lstencil_in1:
    xorq    %r11, %r11
.Lstencil_ip1_done:

    /* j-1 */
    testq   %rcx, %rcx
    jz      .Lstencil_j0
    leaq    (%rdi), %r10
    subq    -96(%rbp), %r10           /* u_jm1 = u_row - row_stride_bytes */
    jmp     .Lstencil_j_done
.Lstencil_j0:
    xorq    %r10, %r10
.Lstencil_j_done:

    /* j+1 */
    movq    %rcx, %rbx
    incq    %rbx
    cmpq    %r14, %rbx
    jge     .Lstencil_jn1
    leaq    (%rdi), %r8
    addq    -96(%rbp), %r8            /* u_jp1 = u_row + row_stride_bytes */
    jmp     .Lstencil_jp1_done
.Lstencil_jn1:
    xorq    %r8, %r8
.Lstencil_jp1_done:

    /* Loop over k */
    movq    %r13, %rbx                /* nz */
    xorq    %rax, %rax                /* k = 0 */
.Lstencil_loop_k:
    cmpq    %rbx, %rax
    jge     .Lstencil_end_k

    /* Compute stencil for point (i,j,k) */
    /* val = 6*u[k] */
    movsd   (%rdi,%rax,8), %xmm0
    mulsd   .LC6(%rip), %xmm0         /* multiply by 6.0 */

    /* subtract u_im1[k] if exists */
    testq   %r12, %r12
    jz      .Lstencil_no_im1
    movsd   (%r12,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lstencil_no_im1:

    /* subtract u_ip1[k] */
    testq   %r11, %r11
    jz      .Lstencil_no_ip1
    movsd   (%r11,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lstencil_no_ip1:

    /* subtract u_jm1[k] */
    testq   %r10, %r10
    jz      .Lstencil_no_jm1
    movsd   (%r10,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lstencil_no_jm1:

    /* subtract u_jp1[k] */
    testq   %r8, %r8
    jz      .Lstencil_no_jp1
    movsd   (%r8,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lstencil_no_jp1:

    /* subtract u[k-1] if k>0 */
    testq   %rax, %rax
    jz      .Lstencil_no_km1
    movsd   -8(%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lstencil_no_km1:

    /* subtract u[k+1] if k<nz-1 */
    movq    %rax, %rcx
    incq    %rcx
    cmpq    %rbx, %rcx
    jge     .Lstencil_no_kp1
    movsd   8(%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lstencil_no_kp1:

    /* store result */
    movsd   %xmm0, (%rsi,%rax,8)

    incq    %rax
    jmp     .Lstencil_loop_k
.Lstencil_end_k:

    incq    %rcx
    jmp     .Lstencil_loop_j
.Lstencil_end_j:

    incq    %rax
    jmp     .Lstencil_loop_i
.Lstencil_end_i:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* Constant 6.0 */
.section .rodata
.align 8
.LC6:
    .long 0x00000000
    .long 0x40180000                  /* 6.0 in double */

.section .text
