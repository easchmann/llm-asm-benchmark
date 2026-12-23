/*
 * Conjugate Gradient solver for 3D Poisson problem
 * double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 *
 * This implementation uses AVX2 for vectorized dot products and AXPY operations.
 * The apply() stencil is implemented with scalar loops for simplicity and correctness.
 *
 * System V AMD64 calling convention.
 */

.section .rodata
.align 32
six:    .double 6.0

.text
.align 16
.globl cg
.type cg, @function
cg:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack frame: after 6 pushes, RSP points to saved r15.
     * 7th argument (work) is at 56(%rsp) (48 bytes pushes + 8 return addr). */
    movq    56(%rsp), %r10        /* work pointer */

    /* Allocate local stack space (128 bytes, 16-byte aligned) */
    subq    $128, %rsp
    /* Stack layout (relative to current %rsp):
     *   0-7:   r_ptr
     *   8-15:  p_ptr
     *  16-23:  q_ptr
     *  24-31: stride_i (elements)
     *  32-39: stride_j (elements)
     *  40-47: n (total elements)
     *  48-55: stride_i_bytes
     *  56-63: stride_j_bytes
     *  64-71: temp ptr_jp1
     *  72-79: temp base_index
     *  80-87: temp loop counter
     *  88-95: saved k (for apply temp)
     *  96-103: padding
     *  104-111: padding
     *  112-119: padding
     *  120-127: padding
     */

    /* Save arguments in callee-saved registers */
    movq    %rdi, %rbx            /* nx */
    movq    %rsi, %rbp            /* ny */
    movq    %rdx, %r12            /* nz */
    movq    %rcx, %r13            /* iters */
    movq    %r8,  %r14            /* b_ptr */
    movq    %r9,  %r15            /* x_ptr */

    /* Compute n = nx * ny * nz */
    movq    %rbx, %rax
    imulq   %rbp, %rax
    imulq   %r12, %rax
    movq    %rax, 40(%rsp)        /* store n */

    /* Compute strides (in elements) */
    movq    %rbp, %rax
    imulq   %r12, %rax            /* ny * nz */
    movq    %rax, 24(%rsp)        /* stride_i */
    movq    %r12, 32(%rsp)        /* stride_j = nz */

    /* Compute strides in bytes */
    movq    %rax, %rdx
    shlq    $3, %rdx              /* stride_i * 8 */
    movq    %rdx, 48(%rsp)        /* stride_i_bytes */
    movq    %r12, %rdx
    shlq    $3, %rdx              /* nz * 8 */
    movq    %rdx, 56(%rsp)        /* stride_j_bytes */

    /* Set up r, p, q pointers */
    movq    %r10, 0(%rsp)         /* r_ptr = work */
    movq    40(%rsp), %rdx        /* n */
    leaq    (%r10,%rdx,8), %rax
    movq    %rax, 8(%rsp)         /* p_ptr = work + 8*n */
    /* q_ptr = work + 16*n */
    movq    %rdx, %rax
    shlq    $4, %rax              /* n * 16 */
    addq    %r10, %rax
    movq    %rax, 16(%rsp)        /* q_ptr */

    /* ----------------------------------------------------------------------
     * INITIAL APPLY: q = A * x
     * u = x_ptr (in r15), v = q_ptr (in 16(%rsp))
     * ---------------------------------------------------------------------- */
    movq    %r15, %rdi            /* u = x */
    movq    16(%rsp), %rsi        /* v = q */
    call    apply_stencil         /* uses caller-saved regs, preserves callee-saved */

    /* ----------------------------------------------------------------------
     * INITIALIZE r and p: r = b - q; p = r
     * Vectorized with AVX2 (4 doubles per iteration)
     * ---------------------------------------------------------------------- */
    movq    0(%rsp), %rdi         /* r_ptr */
    movq    %r14, %rsi            /* b_ptr */
    movq    16(%rsp), %rdx        /* q_ptr */
    movq    8(%rsp), %rcx         /* p_ptr */
    movq    40(%rsp), %r8         /* n */
    vxorpd  %ymm0, %ymm0, %ymm0   /* zero for dot product later */
    /* We'll do the loop manually */
    movq    %r8, %rax             /* rax = n */
    shrq    $2, %rax              /* n/4 */
    testq   %rax, %rax
    jz      init_scalar_loop
init_vector_loop:
    vmovupd (%rsi), %ymm1         /* load b */
    vmovupd (%rdx), %ymm2         /* load q */
    vsubpd  %ymm2, %ymm1, %ymm1   /* r = b - q */
    vmovupd %ymm1, (%rdi)         /* store r */
    vmovupd %ymm1, (%rcx)         /* store p = r */
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rdi
    addq    $32, %rcx
    decq    %rax
    jnz     init_vector_loop

init_scalar_loop:
    /* Handle remainder elements (n % 4) */
    movq    40(%rsp), %rax        /* n */
    andq    $3, %rax              /* remainder */
    testq   %rax, %rax
    jz      init_done
    movq    0(%rsp), %rdi         /* r_ptr */
    movq    %r14, %rsi            /* b_ptr */
    movq    16(%rsp), %rdx        /* q_ptr */
    movq    8(%rsp), %rcx         /* p_ptr */
    /* We need to recompute base pointers for remainder */
    movq    40(%rsp), %r8         /* n */
    subq    %rax, %r8             /* r8 = n - rem */
    leaq    (%rsi,%r8,8), %rsi
    leaq    (%rdx,%r8,8), %rdx
    leaq    (%rdi,%r8,8), %rdi
    leaq    (%rcx,%r8,8), %rcx
init_scalar_loop_body:
    movsd   (%rsi), %xmm0
    subsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   %xmm0, (%rcx)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rdi
    addq    $8, %rcx
    decq    %rax
    jnz     init_scalar_loop_body

init_done:
    /* ----------------------------------------------------------------------
     * COMPUTE rr = dot(r, r)
     * ---------------------------------------------------------------------- */
    movq    0(%rsp), %rdi         /* r_ptr */
    movq    40(%rsp), %rax        /* n */
    call    dot_product           /* returns sum in xmm0 */
    vmovsd  %xmm0, %xmm6          /* rr = dot(r,r) (xmm6 callee-saved) */

    /* ----------------------------------------------------------------------
     * MAIN CG LOOP
     * ---------------------------------------------------------------------- */
    testq   %r13, %r13            /* iters */
    jz      cg_done               /* if iters == 0, skip loop */

cg_loop:
    /* ----- APPLY: q = A * p ----- */
    movq    8(%rsp), %rdi         /* u = p */
    movq    16(%rsp), %rsi        /* v = q */
    call    apply_stencil

    /* ----- dot(p, q) ----- */
    movq    8(%rsp), %rdi         /* p */
    movq    16(%rsp), %rsi        /* q */
    movq    40(%rsp), %rax        /* n */
    call    dot_product           /* result in xmm0 */
    vdivsd  %xmm0, %xmm6, %xmm1   /* alpha = rr / dot(p,q) */

    /* ----- x += alpha * p; r -= alpha * q ----- */
    /* Vectorized AXPY for x and r */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = alpha */
    movq    8(%rsp), %rdi         /* p */
    movq    16(%rsp), %rsi        /* q */
    movq    %r15, %rdx            /* x */
    movq    0(%rsp), %rcx         /* r */
    movq    40(%rsp), %r8         /* n */
    shrq    $2, %r8
    testq   %r8, %r8
    jz      axpy_scalar
axpy_vector_loop:
    vmovupd (%rdi), %ymm2         /* p */
    vmulpd  %ymm1, %ymm2, %ymm2   /* alpha * p */
    vmovupd (%rdx), %ymm3         /* x */
    vaddpd  %ymm2, %ymm3, %ymm3   /* x += alpha*p */
    vmovupd %ymm3, (%rdx)         /* store x */

    vmovupd (%rsi), %ymm2         /* q */
    vmulpd  %ymm1, %ymm2, %ymm2   /* alpha * q */
    vmovupd (%rcx), %ymm3         /* r */
    vsubpd  %ymm2, %ymm3, %ymm3   /* r -= alpha*q */
    vmovupd %ymm3, (%rcx)         /* store r */

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx
    decq    %r8
    jnz     axpy_vector_loop

axpy_scalar:
    /* remainder */
    movq    40(%rsp), %r8         /* n */
    movq    %r8, %rax
    andq    $3, %rax              /* rem */
    testq   %rax, %rax
    jz      axpy_done
    subq    %rax, %r8             /* r8 = n - rem */
    leaq    (%rdi,%r8,8), %rdi
    leaq    (%rsi,%r8,8), %rsi
    leaq    (%rdx,%r8,8), %rdx
    leaq    (%rcx,%r8,8), %rcx
axpy_scalar_loop:
    movsd   (%rdi), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdx)

    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    subsd   (%rcx), %xmm0
    movsd   %xmm0, (%rcx)

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rax
    jnz     axpy_scalar_loop

axpy_done:
    /* ----- rr_new = dot(r, r) ----- */
    movq    0(%rsp), %rdi         /* r */
    movq    40(%rsp), %rax        /* n */
    call    dot_product           /* result in xmm0 */
    vmovsd  %xmm0, %xmm7          /* rr_new */

    /* ----- beta = rr_new / rr ----- */
    vdivsd  %xmm6, %xmm7, %xmm2   /* beta = rr_new / rr */

    /* ----- p = r + beta * p ----- */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = beta */
    movq    0(%rsp), %rdi         /* r */
    movq    8(%rsp), %rsi         /* p */
    movq    40(%rsp), %r8         /* n */
    shrq    $2, %r8
    testq   %r8, %r8
    jz      p_update_scalar
p_update_vector_loop:
    vmovupd (%rsi), %ymm0         /* p */
    vmulpd  %ymm2, %ymm0, %ymm0   /* beta * p */
    vmovupd (%rdi), %ymm1         /* r */
    vaddpd  %ymm0, %ymm1, %ymm1   /* r + beta*p */
    vmovupd %ymm1, (%rsi)         /* store p */
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %r8
    jnz     p_update_vector_loop

p_update_scalar:
    movq    40(%rsp), %r8
    movq    %r8, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      p_update_done
    subq    %rax, %r8
    leaq    (%rdi,%r8,8), %rdi
    leaq    (%rsi,%r8,8), %rsi
p_update_scalar_loop:
    movsd   (%rsi), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%rdi), %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     p_update_scalar_loop

p_update_done:
    /* ----- rr = rr_new ----- */
    vmovsd  %xmm7, %xmm6

    /* ----- loop counter ----- */
    decq    %r13
    jnz     cg_loop

cg_done:
    /* Return rr in xmm0 */
    vmovsd  %xmm6, %xmm0

    /* Epilogue */
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* -------------------------------------------------------------------------
 * apply_stencil: computes v = A * u for 3D 7-point stencil
 * Inputs (caller-saved regs):
 *   rdi = u (const double*)
 *   rsi = v (double*)
 *   rbx = nx, rbp = ny, r12 = nz (callee-saved, read-only)
 *   stack: 24(%rsp)=stride_i, 32(%rsp)=stride_j,
 *          48(%rsp)=stride_i_bytes, 56(%rsp)=stride_j_bytes,
 *          64(%rsp)=temp ptr_jp1, 72(%rsp)=temp base_index,
 *          88(%rsp)=saved k
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, xmm0, xmm1, xmm2
 * ------------------------------------------------------------------------- */
.align 16
apply_stencil:
    /* Load strides */
    movq    48(%rsp), %r10        /* stride_i_bytes */
    movq    56(%rsp), %r11        /* stride_j_bytes */

    /* Outer loop i */
    xorq    %rax, %rax            /* i = 0 */
.apply_loop_i:
    cmpq    %rbx, %rax
    jge     .apply_end_i

    /* Inner loop j */
    xorq    %rcx, %rcx            /* j = 0 */
.apply_loop_j:
    cmpq    %rbp, %rcx
    jge     .apply_end_j

    /* Compute base index = (i*ny + j)*nz */
    movq    %rax, %rdx
    imulq   %rbp, %rdx            /* i*ny */
    addq    %rcx, %rdx            /* +j */
    imulq   %r12, %rdx            /* *nz */
    movq    %rdx, 72(%rsp)        /* save base_index */

    /* ptr_center = u + base_index*8 */
    leaq    (%rdi,%rdx,8), %r8    /* r8 = ptr_center */

    /* ptr_im1 */
    testq   %rax, %rax
    jz      .apply_im1_zero
    leaq    (%r8), %r9
    subq    %r10, %r9             /* r9 = ptr_im1 */
    jmp     .apply_im1_done
.apply_im1_zero:
    xorq    %r9, %r9
.apply_im1_done:

    /* ptr_ip1 */
    movq    %rbx, %rdx
    decq    %rdx                  /* nx-1 */
    cmpq    %rax, %rdx
    jl      .apply_ip1_zero
    leaq    (%r8), %r10
    addq    48(%rsp), %r10        /* r10 = ptr_ip1 (use r10 as temp) */
    jmp     .apply_ip1_done
.apply_ip1_zero:
    xorq    %r10, %r10
.apply_ip1_done:

    /* ptr_jm1 */
    testq   %rcx, %rcx
    jz      .apply_jm1_zero
    leaq    (%r8), %r11
    subq    %r11, %r11            /* wait, we need stride_j_bytes */
    /* Actually, we have stride_j_bytes in 56(%rsp) */
    movq    56(%rsp), %rdx
    leaq    (%r8), %r11
    subq    %rdx, %r11            /* r11 = ptr_jm1 */
    jmp     .apply_jm1_done
.apply_jm1_zero:
    xorq    %r11, %r11
.apply_jm1_done:

    /* ptr_jp1 */
    movq    %rbp, %rdx
    decq    %rdx                  /* ny-1 */
    cmpq    %rcx, %rdx
    jl      .apply_jp1_zero
    movq    56(%rsp), %rdx        /* stride_j_bytes */
    leaq    (%r8), %rax
    addq    %rdx, %rax            /* rax = ptr_jp1 */
    movq    %rax, 64(%rsp)        /* save ptr_jp1 */
    jmp     .apply_jp1_done
.apply_jp1_zero:
    movq    $0, 64(%rsp)
.apply_jp1_done:

    /* v_row = v + base_index*8 */
    movq    72(%rsp), %rdx        /* base_index */
    leaq    (%rsi,%rdx,8), %rdx   /* rdx = v_row */

    /* Inner loop k */
    xorq    %rax, %rax            /* k = 0 */
.apply_loop_k:
    cmpq    %r12, %rax
    jge     .apply_end_k

    /* s = 6 * u[center] */
    movsd   (%r8,%rax,8), %xmm0
    mulsd   six(%rip), %xmm0

    /* i>0: subtract im1 */
    testq   %r9, %r9
    jz      .apply_skip_im1
    subsd   (%r9,%rax,8), %xmm0
.apply_skip_im1:

    /* i<nx-1: subtract ip1 */
    testq   %r10, %r10
    jz      .apply_skip_ip1
    subsd   (%r10,%rax,8), %xmm0
.apply_skip_ip1:

    /* j>0: subtract jm1 */
    testq   %r11, %r11
    jz      .apply_skip_jm1
    subsd   (%r11,%rax,8), %xmm0
.apply_skip_jm1:

    /* j<ny-1: subtract jp1 */
    movq    64(%rsp), %rcx
    testq   %rcx, %rcx
    jz      .apply_skip_jp1
    subsd   (%rcx,%rax,8), %xmm0
.apply_skip_jp1:

    /* k>0: subtract km1 */
    testq   %rax, %rax
    jz      .apply_skip_km1
    subsd   -8(%r8,%rax,8), %xmm0
.apply_skip_km1:

    /* k<nz-1: subtract kp1 */
    movq    %r12, %rcx
    decq    %rcx
    cmpq    %rax, %rcx
    jl      .apply_skip_kp1
    subsd   8(%r8,%rax,8), %xmm0
.apply_skip_kp1:

    /* Store to v */
    movsd   %xmm0, (%rdx,%rax,8)

    incq    %rax
    jmp     .apply_loop_k

.apply_end_k:
    incq    %rcx
    jmp     .apply_loop_j

.apply_end_j:
    incq    %rax
    jmp     .apply_loop_i

.apply_end_i:
    ret

/* -------------------------------------------------------------------------
 * dot_product: computes dot product of two double arrays
 * Inputs:
 *   rdi = a (const double*)
 *   rsi = b (const double*)
 *   rax = n (size_t)
 * Returns: sum in xmm0
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm3
 * ------------------------------------------------------------------------- */
.align 16
dot_product:
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator */
    movq    %rax, %rcx
    shrq    $2, %rcx              /* n/4 */
    testq   %rcx, %rcx
    jz      dot_scalar_loop
dot_vector_loop:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     dot_vector_loop

dot_scalar_loop:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* result in xmm0[0] */

    /* Handle remainder (n % 4) */
    movq    %rax, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      dot_done
    subq    %rcx, %rax            /* rax = n - rem */
    leaq    (%rdi,%rax,8), %rdi
    leaq    (%rsi,%rax,8), %rsi
dot_scalar_loop_body:
    movsd   (%rdi), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     dot_scalar_loop_body

dot_done:
    ret

.size cg, .-cg
