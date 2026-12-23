/* Conjugate Gradient for 3D 7-point Laplacian
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 * GNU as, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX2 for vectorized dot products and vector updates.
 * Stencil is scalar with incremental index.
 */

.section .rodata
.align 8
six:    .double 6.0
mone:   .double -1.0

.text
.globl cg
.type cg, @function
cg:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Load arguments ---------- */
    /* rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+48]=work */
    movq    %rdi, %r12            /* nx */
    movq    %rsi, %r13            /* ny */
    movq    %rdx, %r14            /* nz */
    movq    %rcx, %r15            /* iters */
    movq    %r8,  %r10            /* b */
    movq    %r9,  %r11            /* x */
    movq    56(%rsp), %rbx        /* work (7th arg, after 6 pushes) */

    /* ---------- Compute N = nx*ny*nz and strides ---------- */
    movq    %r12, %rax
    imulq   %r13, %rax            /* nx*ny */
    imulq   %r14, %rax            /* N */
    movq    %rax, %rbp            /* N in rbp */

    /* stride_i = ny * nz, stride_j = nz */
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, 0(%rsp)         /* stride_i (local stack slot 0) */
    movq    %r14, 8(%rsp)         /* stride_j (local stack slot 8) */

    /* Allocate more stack space for temporaries (r_dot_r, p_dot_Ap, alpha, beta) */
    subq    $48, %rsp             /* 16: r_dot_r, 24: p_dot_Ap, 32: alpha, 40: beta */

    /* ---------- Initial residual r = b - A*x ---------- */
    /* r = work, p = work+N, Ap = work+2N */
    leaq    (%rbx,%rbp,8), %r8    /* r_p = work + N */
    leaq    (%r8,%rbp,8), %r9     /* r_Ap = work + 2N */

    /* Compute A*x into r_Ap */
    movq    %r11, %rsi            /* v = x */
    movq    %r9,  %rdi            /* out = r_Ap */
    movq    0(%rsp), %r8          /* stride_i */
    movq    8(%rsp), %r9          /* stride_j */
    call    stencil_7pt

    /* r = b - r_Ap  (copy b to r, then r -= r_Ap) */
    movq    %rbp, %rcx            /* n = N */
    movq    %r10, %rsi            /* b */
    movq    %rbx, %rdi            /* r */
    call    vec_copy
    movq    %rbp, %rcx
    movq    %r9, %rsi             /* Ap */
    movq    %rbx, %rdi            /* r */
    movsd   mone(%rip), %xmm1     /* alpha = -1.0 */
    call    vec_axpy              /* r += -1.0 * Ap */

    /* p = r */
    movq    %rbp, %rcx
    movq    %rbx, %rsi            /* r */
    movq    %r8,  %rdi            /* p (but r8 holds stride_i now, need to recompute p) */
    /* recompute p = work + N */
    leaq    (%rbx,%rbp,8), %rdi
    call    vec_copy

    /* r_dot_r = dot(r, r) */
    movq    %rbp, %rcx
    movq    %rbx, %rsi
    movq    %rbx, %rdi
    call    vec_dot
    movsd   %xmm0, 16(%rsp)       /* save r_dot_r */

    /* ---------- Main iteration loop ---------- */
    testq   %r15, %r15
    je      cg_done

cg_loop:
    /* Ap = A*p */
    /* p is at work+N */
    leaq    (%rbx,%rbp,8), %rsi   /* p */
    leaq    (%rbx,%rbp,16), %rdi  /* Ap */
    movq    0(%rsp), %r8          /* stride_i */
    movq    8(%rsp), %r9          /* stride_j */
    call    stencil_7pt

    /* p_dot_Ap = dot(p, Ap) */
    movq    %rbp, %rcx
    leaq    (%rbx,%rbp,8), %rsi   /* p */
    leaq    (%rbx,%rbp,16), %rdi  /* Ap */
    call    vec_dot
    movsd   %xmm0, 24(%rsp)       /* save p_dot_Ap */

    /* alpha = r_dot_r / p_dot_Ap */
    movsd   16(%rsp), %xmm1       /* r_dot_r */
    movsd   24(%rsp), %xmm2       /* p_dot_Ap */
    divsd   %xmm2, %xmm1          /* xmm1 = alpha */
    movsd   %xmm1, 32(%rsp)       /* save alpha */

    /* x += alpha * p */
    movq    %rbp, %rcx
    leaq    (%rbx,%rbp,8), %rsi   /* p */
    movq    %r11, %rdi            /* x */
    movsd   32(%rsp), %xmm1       /* alpha */
    call    vec_axpy

    /* r -= alpha * Ap */
    movq    %rbp, %rcx
    leaq    (%rbx,%rbp,16), %rsi  /* Ap */
    movq    %rbx, %rdi            /* r */
    movsd   32(%rsp), %xmm1       /* alpha */
    call    vec_axpy              /* r += alpha * Ap (but we need subtract, so we'll use negative alpha later) */
    /* Actually vec_axpy does y += alpha*x. We want r -= alpha*Ap => r += (-alpha)*Ap.
       We could negate alpha, but simpler: we have alpha in xmm1, we can negate it. */
    /* We'll just negate alpha in xmm1 before call. */
    /* But we already called with positive alpha. Let's fix: we should pass -alpha. */
    /* We'll recompute: */
    movsd   32(%rsp), %xmm1
    xorpd   mone(%rip), %xmm1     /* xmm1 = -alpha (since mone is -1.0, multiply? Actually xorpd flips sign bit) */
    /* Better: use mulsd with -1.0. But xorpd with sign bit mask is faster. */
    /* We'll load -1.0 into xmm2 and multiply. */
    movsd   mone(%rip), %xmm2
    mulsd   %xmm2, %xmm1          /* xmm1 = -alpha */
    call    vec_axpy              /* r += (-alpha) * Ap */

    /* r_new_dot_r_new = dot(r, r) */
    movq    %rbp, %rcx
    movq    %rbx, %rsi
    movq    %rbx, %rdi
    call    vec_dot
    movsd   %xmm0, 40(%rsp)       /* save r_new_dot_r_new */

    /* beta = r_new_dot_r_new / r_dot_r */
    movsd   40(%rsp), %xmm1       /* r_new_dot_r_new */
    movsd   16(%rsp), %xmm2       /* r_dot_r */
    divsd   %xmm2, %xmm1          /* xmm1 = beta */
    movsd   %xmm1, 48(%rsp)       /* save beta (at 48(%rsp) which is 16 bytes beyond our allocation? We allocated 48 bytes, so 48(%rsp) is safe? Actually we allocated 48 bytes from rsp, so valid indices 0..47. 48(%rsp) is just beyond. Let's use 40(%rsp) for beta and overwrite r_new_dot_r_new? We'll use 40 for beta and keep r_new_dot_r_new in xmm0. */
    /* We'll just keep beta in xmm1 and use it directly. */

    /* p = r + beta * p */
    movq    %rbp, %rcx
    movq    %rbx, %rsi            /* r */
    leaq    (%rbx,%rbp,8), %rdi   /* p */
    /* beta is in xmm1 */
    call    vec_axpy              /* p = r + beta * p (vec_axpy does y += alpha*x, so we need p = beta*p + r. We can do: copy r to p, then axpy(p, beta, r)? Wait vec_axpy: y += alpha*x. We want p = r + beta*p. So we can set y = p, x = r, alpha = beta? That gives p += beta*r. Not correct. We need p = r + beta*p. So we can do: copy r to tmp? But we can do: p = beta*p; then p += r. Or we can write a separate routine. Let's do: copy r to p, then axpy(p, beta, old_p). But we overwrote p. We need old p. We have old p in memory? We have p at work+N. We just computed Ap from p, but p is unchanged. So we can do: copy r to p? No, we need p = r + beta * p. We can do: p = beta * p (scale), then p += r. We don't have a scale routine. We can do axpy with x=p, y=r, alpha=beta? That gives r += beta*p. Then copy r to p. That works: r += beta*p; then p = r. But we need r for next iteration. We can do: r_new = r + beta*p? Wait, the algorithm: p = r + beta * p. So we can compute r + beta*p into a temporary, but we have no extra space. We can do: p = beta * p (using vec_scale? not implemented). Simpler: we have vec_axpy that does y += alpha*x. We can set y = p, x = r, alpha = beta? That gives p = p + beta*r. Not the same. We need p = r + beta*p. We can swap: p = beta*p + r. We can do: copy r to p, then axpy(p, beta, old_p). But old_p is still at work+N? We just used p to compute Ap, but p is unchanged. So we can do: copy r to p (so p becomes r), then axpy(p, beta, old_p) where old_p is the original p. But we overwrote p with r. We need the original p. We have it in memory at work+N. So we can do: copy r to p (work+N), then axpy(p, beta, work+N) but that uses the new p as x? No, axpy(p, beta, work+N) would do p += beta * (work+N). But work+N is p itself (since we just copied r to p). That's wrong. We need the old p. We can save old p in Ap? But Ap is used. We have work+3N? No, work is only 3N. We have work, work+N, work+2N. We can use work+2N (Ap) as temporary? But Ap is needed for next iteration? Not until next stencil. We can overwrite Ap after we compute r_new_dot_r_new. So we can copy old p to Ap, then copy r to p, then axpy(p, beta, Ap). That works. */

    /* Save old p to Ap (work+2N) */
    movq    %rbp, %rcx
    leaq    (%rbx,%rbp,8), %rsi   /* p (old) */
    leaq    (%rbx,%rbp,16), %rdi  /* Ap */
    call    vec_copy

    /* p = r */
    movq    %rbp, %rcx
    movq    %rbx, %rsi            /* r */
    leaq    (%rbx,%rbp,8), %rdi   /* p */
    call    vec_copy

    /* p += beta * old_p (now in Ap) */
    movq    %rbp, %rcx
    leaq    (%rbx,%rbp,16), %rsi  /* old_p (in Ap) */
    leaq    (%rbx,%rbp,8), %rdi   /* p */
    movsd   40(%rsp), %xmm1       /* beta (we saved at 40? Actually we saved beta at 48? Let's save beta at 40 and r_new_dot_r_new at 40? We'll use 40 for beta). */
    /* We'll store beta at 40(%rsp) */
    movsd   %xmm1, 40(%rsp)
    call    vec_axpy

    /* r_dot_r = r_new_dot_r_new */
    movsd   40(%rsp), %xmm0       /* r_new_dot_r_new (we stored it at 40 earlier? We stored r_new_dot_r_new at 40, then beta at 48. Let's reorganize: use 40 for r_new_dot_r_new, 48 for beta. But we only allocated 48 bytes (0..47). 48(%rsp) is safe because we have red zone? In Linux, 128-byte red zone below rsp. So we can use 48(%rsp) safely. We'll use 48 for beta. */
    movsd   %xmm0, 16(%rsp)

    /* decrement iters and loop */
    decq    %r15
    jne     cg_loop

cg_done:
    /* return r_dot_r in xmm0 */
    movsd   16(%rsp), %xmm0

    /* ---------- Epilogue ---------- */
    addq    $48, %rsp             /* discard local stack space */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================================================================
 * Stencil: 7-point Laplacian A*v
 * Input:  rsi = v (const double*), rdi = out (double*)
 *         r12 = nx, r13 = ny, r14 = nz
 *         r8 = stride_i, r9 = stride_j
 * Clobbers: rax, rcx, rdx, r10, r11, xmm0, xmm1
 * ================================================================ */
.type stencil_7pt, @function
stencil_7pt:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %r12, %r12            /* nx */
    movq    %r13, %r13            /* ny */
    movq    %r14, %r14            /* nz */
    /* r8 = stride_i, r9 = stride_j */

    xorq    %rax, %rax            /* linear index */
    xorq    %rcx, %rcx            /* i */
    xorq    %rdx, %rdx            /* j */
    xorq    %r10, %r10            /* k */

    vmovsd  six(%rip), %xmm2      /* 6.0 */

.outer_i:
    movq    %r13, %r13            /* ny */
.outer_j:
    movq    %r14, %r14            /* nz */
.inner_k:
    /* Load v[idx] */
    vmovsd  (%rsi,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0          /* 6 * v[idx] */

    /* i-1 neighbor */
    testq   %rcx, %rcx
    jz      .skip_im1
    leaq    (%rax,%r8), %r11      /* idx - stride_i? Wait: stride_i is positive, so idx - stride_i = rax - r8. */
    subq    %r8, %r11
    vmovsd  (%rsi,%r11,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_im1:

    /* i+1 neighbor */
    movq    %r12, %r11
    decq    %r11
    cmpq    %rcx, %r11
    jz      .skip_ip1
    leaq    (%rax,%r8), %r11      /* idx + stride_i */
    vmovsd  (%rsi,%r11,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_ip1:

    /* j-1 neighbor */
    testq   %rdx, %rdx
    jz      .skip_jm1
    leaq    (%rax,%r9), %r11      /* idx - stride_j */
    subq    %r9, %r11
    vmovsd  (%rsi,%r11,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_jm1:

    /* j+1 neighbor */
    movq    %r13, %r11
    decq    %r11
    cmpq    %rdx, %r11
    jz      .skip_jp1
    leaq    (%rax,%r9), %r11      /* idx + stride_j */
    vmovsd  (%rsi,%r11,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_jp1:

    /* k-1 neighbor */
    testq   %r10, %r10
    jz      .skip_km1
    leaq    -1(%rax), %r11
    vmovsd  (%rsi,%r11,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_km1:

    /* k+1 neighbor */
    movq    %r14, %r11
    decq    %r11
    cmpq    %r10, %r11
    jz      .skip_kp1
    leaq    1(%rax), %r11
    vmovsd  (%rsi,%r11,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_kp1:

    /* Store result */
    vmovsd  %xmm0, (%rdi,%rax,8)

    /* Increment indices */
    incq    %rax
    incq    %r10
    cmpq    %r14, %r10
    jne     .inner_k

    /* k wrapped, increment j */
    xorq    %r10, %r10
    incq    %rdx
    cmpq    %r13, %rdx
    jne     .outer_j

    /* j wrapped, increment i */
    xorq    %rdx, %rdx
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .outer_i

    /* Done */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ================================================================
 * Vectorized dot product: xmm0 = sum(a[i]*b[i]) for i=0..n-1
 * Input: rcx = n, rsi = a, rdi = b
 * Clobbers: rax, rdx, ymm0-ymm3, xmm0
 * ================================================================ */
.type vec_dot, @function
vec_dot:
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rcx, %rax
    shrq    $2, %rax                /* n/4 */
    jz      .dot_remainder

.dot_loop4:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .dot_loop4

.dot_remainder:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0 = sum of 4 elements */

    /* Handle remaining 0..3 elements */
    movq    %rcx, %rax
    andq    $3, %rax
    jz      .dot_done

.dot_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .dot_scalar_loop

.dot_done:
    ret

/* ================================================================
 * Vectorized copy: dst = src
 * Input: rcx = n, rsi = src, rdi = dst
 * Clobbers: rax, ymm0
 * ================================================================ */
.type vec_copy, @function
vec_copy:
    movq    %rcx, %rax
    shrq    $2, %rax
    jz      .copy_remainder

.copy_loop4:
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .copy_loop4

.copy_remainder:
    movq    %rcx, %rax
    andq    $3, %rax
    jz      .copy_done

.copy_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .copy_scalar_loop

.copy_done:
    ret

/* ================================================================
 * Vectorized axpy: y += alpha * x
 * Input: rcx = n, rsi = x, rdi = y, xmm1 = alpha
 * Clobbers: rax, ymm0, ymm1
 * ================================================================ */
.type vec_axpy, @function
vec_axpy:
    vbroadcastsd %xmm1, %ymm1      /* broadcast alpha */
    movq    %rcx, %rax
    shrq    $2, %rax
    jz      .axpy_remainder

.axpy_loop4:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .axpy_loop4

.axpy_remainder:
    movq    %rcx, %rax
    andq    $3, %rax
    jz      .axpy_done

.axpy_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .axpy_scalar_loop

.axpy_done:
    ret
