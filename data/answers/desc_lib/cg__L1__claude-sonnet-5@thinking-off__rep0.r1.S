/* cg.S - Conjugate Gradient solver for a 3D 7-point stencil (Poisson-like)
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * work layout: r = work + 0*n, p = work + 1*n, q = work + 2*n
 * where n = nx*ny*nz.
 *
 * System V AMD64 calling convention:
 *   rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work (7th arg, on stack)
 */

    .text

/* ---------------------------------------------------------------------
 * Internal helper: apply_A
 * out[idx] = 6*u[idx] - sum_{6 neighbors inside grid} u[neighbor]
 *
 * Expects (persistent, set by caller, not clobbered by this routine):
 *   r12 = nx
 *   r13 = ny
 *   r14 = nz
 * Arguments (passed in registers, clobbered):
 *   rbx = pointer to u   (input)
 *   rbp = pointer to out (output)
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0
 * --------------------------------------------------------------------- */
    .p2align 4
apply_A:
    xorq %r8, %r8            /* i = 0 */
.A_i_loop:
    cmpq %r12, %r8
    jge .A_done
    xorq %r9, %r9            /* j = 0 */
.A_j_loop:
    cmpq %r13, %r9
    jge .A_i_next
    /* base = (i*ny + j)*nz */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r14, %rax
    xorq %r10, %r10          /* k = 0 */
.A_k_loop:
    cmpq %r14, %r10
    jge .A_j_next
    leaq (%rax,%r10), %r11    /* idx = base + k */

    vmovsd (%rbx,%r11,8), %xmm0
    vmulsd six_const(%rip), %xmm0, %xmm0

    /* neighbor i-1 : idx - ny*nz, valid if i>0 */
    testq %r8, %r8
    jz .A_no_im1
    movq %r13, %rdx
    imulq %r14, %rdx
    movq %r11, %rsi
    subq %rdx, %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.A_no_im1:
    /* neighbor i+1 : idx + ny*nz, valid if i+1 < nx */
    leaq 1(%r8), %rcx
    cmpq %r12, %rcx
    jge .A_no_ip1
    movq %r13, %rdx
    imulq %r14, %rdx
    movq %r11, %rsi
    addq %rdx, %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.A_no_ip1:
    /* neighbor j-1 : idx - nz, valid if j>0 */
    testq %r9, %r9
    jz .A_no_jm1
    movq %r11, %rsi
    subq %r14, %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.A_no_jm1:
    /* neighbor j+1 : idx + nz, valid if j+1 < ny */
    leaq 1(%r9), %rcx
    cmpq %r13, %rcx
    jge .A_no_jp1
    movq %r11, %rsi
    addq %r14, %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.A_no_jp1:
    /* neighbor k-1 : idx - 1, valid if k>0 */
    testq %r10, %r10
    jz .A_no_km1
    leaq -1(%r11), %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.A_no_km1:
    /* neighbor k+1 : idx + 1, valid if k+1 < nz */
    leaq 1(%r10), %rcx
    cmpq %r14, %rcx
    jge .A_no_kp1
    leaq 1(%r11), %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.A_no_kp1:

    vmovsd %xmm0, (%rbp,%r11,8)

    incq %r10
    jmp .A_k_loop
.A_j_next:
    incq %r9
    jmp .A_j_loop
.A_i_next:
    incq %r8
    jmp .A_i_loop
.A_done:
    ret

    .p2align 3
six_const:
    .quad 0x4018000000000000   /* 6.0 */

/* ---------------------------------------------------------------------
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 * --------------------------------------------------------------------- */
    .globl cg
    .type cg, @function
    .p2align 4
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp          /* scratch area */

    /* Before our pushes+sub, 7th arg (work) was at [rsp0+8].
       We pushed 6 regs (48 bytes) then subtracted 64 more -> offset 112.
       So work is at [rsp + 112 + 8] = [rsp+120]. */
    movq 120(%rsp), %rax      /* work pointer */

    /* Compute n = nx*ny*nz */
    movq %rdi, %r12              /* nx */
    movq %rsi, %r13              /* ny */
    movq %rdx, %r14              /* nz */
    movq %r12, %r10
    imulq %r13, %r10
    imulq %r14, %r10             /* r10 = n */

    /* Scratch layout relative to rsp:
         [rsp+0]  = iters
         [rsp+8]  = b pointer
         [rsp+16] = x pointer
         [rsp+24] = r pointer
         [rsp+32] = p pointer
         [rsp+40] = q pointer
         [rsp+48] = n
         [rsp+56] = rr
    */
    movq %rcx, 0(%rsp)         /* iters */
    movq %r8, 8(%rsp)          /* b */
    movq %r9, 16(%rsp)         /* x */

    movq %rax, %rbx               /* rbx = work (r array base) */
    movq %rbx, 24(%rsp)           /* r = work */

    leaq (%rax,%r10,8), %rbp      /* p = work + n */
    movq %rbp, 32(%rsp)

    leaq (%rbp,%r10,8), %r11      /* q = work + 2n */
    movq %r11, 40(%rsp)

    movq %r10, 48(%rsp)           /* n */

    /* ---- Step 1: q (temp) = A(x);  r = b - A(x);  p = r ---- */
    movq 16(%rsp), %rbx        /* u = x */
    movq 40(%rsp), %rbp        /* out = q (use q as scratch for A(x)) */
    call apply_A

    /* r = b - A(x)  (A(x) is in q) ; also accumulate rr = r.r */
    movq 8(%rsp), %rdi         /* b */
    movq 40(%rsp), %rsi        /* q (holds A(x)) */
    movq 24(%rsp), %rdx        /* r (dest) */
    movq 48(%rsp), %rcx        /* n */
    vxorpd %ymm1, %ymm1, %ymm1    /* accumulator for rr */
    xorq %rax, %rax               /* index */
    movq %rcx, %r8
    andq $-4, %r8                 /* n rounded down to multiple of 4 */
.init_vec_loop:
    cmpq %r8, %rax
    jge .init_vec_done
    vmovupd (%rdi,%rax,8), %ymm0
    vsubpd (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    vfmadd231pd %ymm0, %ymm0, %ymm1   /* ymm1 += ymm0*ymm0 */
    addq $4, %rax
    jmp .init_vec_loop
.init_vec_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
.init_scalar_loop:
    cmpq %rcx, %rax
    jge .init_scalar_done
    vmovsd (%rdi,%rax,8), %xmm0
    vsubsd (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rax,8)
    vmulsd %xmm0, %xmm0, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    incq %rax
    jmp .init_scalar_loop
.init_scalar_done:
    vmovsd %xmm1, 56(%rsp)   /* rr */

    /* p = r : copy */
    movq 24(%rsp), %rdi       /* r */
    movq 32(%rsp), %rsi       /* p */
    movq 48(%rsp), %rcx       /* n */
    xorq %rax, %rax
.copy_loop:
    cmpq %rcx, %rax
    jge .copy_done
    vmovsd (%rdi,%rax,8), %xmm0
    vmovsd %xmm0, (%rsi,%rax,8)
    incq %rax
    jmp .copy_loop
.copy_done:

    /* ---- Main iteration loop ---- */
    movq 0(%rsp), %r15        /* iters counter */
    xorq %r9, %r9                 /* iteration index */
.iter_loop:
    cmpq %r15, %r9
    jge .iter_done

    /* q = A(p) */
    movq 32(%rsp), %rbx        /* u = p */
    movq 40(%rsp), %rbp        /* out = q */
    call apply_A

    /* pq = p . q */
    movq 32(%rsp), %rdi        /* p */
    movq 40(%rsp), %rsi        /* q */
    movq 48(%rsp), %rcx        /* n */
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %rax, %rax
    movq %rcx, %r8
    andq $-4, %r8
.pq_vec_loop:
    cmpq %r8, %rax
    jge .pq_vec_done
    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd (%rsi,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm0, %ymm1
    addq $4, %rax
    jmp .pq_vec_loop
.pq_vec_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
.pq_scalar_loop:
    cmpq %rcx, %rax
    jge .pq_scalar_done
    vmovsd (%rdi,%rax,8), %xmm0
    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    incq %rax
    jmp .pq_scalar_loop
.pq_scalar_done:
    /* xmm1 = pq (scalar in low 64 bits) */

    /* alpha = rr / pq */
    vmovsd 56(%rsp), %xmm2   /* rr */
    vdivsd %xmm1, %xmm2, %xmm3              /* alpha = rr/pq */

    /* x = x + alpha*p ; r = r - alpha*q ; also compute rr_new = r.r */
    movq 16(%rsp), %rdi       /* x */
    movq 32(%rsp), %rsi       /* p */
    movq 24(%rsp), %rdx       /* r */
    movq 40(%rsp), %r8        /* q */
    movq 48(%rsp), %rcx       /* n */

    vbroadcastsd %xmm3, %ymm4    /* alpha broadcast to 4 lanes */
    vxorpd %ymm1, %ymm1, %ymm1    /* rr_new accumulator */
    xorq %rax, %rax
    movq %rcx, %r10
    andq $-4, %r10
.update_vec_loop:
    cmpq %r10, %rax
    jge .update_vec_done
    vmovupd (%rdi,%rax,8), %ymm0           /* x */
    vmovupd (%rsi,%rax,8), %ymm2           /* p */
    vfmadd231pd %ymm4, %ymm2, %ymm0          /* x += alpha*p */
    vmovupd %ymm0, (%rdi,%rax,8)

    vmovupd (%rdx,%rax,8), %ymm0           /* r */
    vmovupd (%r8,%rax,8), %ymm2            /* q */
    vfnmadd231pd %ymm4, %ymm2, %ymm0         /* r -= alpha*q */
    vmovupd %ymm0, (%rdx,%rax,8)
    vfmadd231pd %ymm0, %ymm0, %ymm1          /* rr_new += r*r */

    addq $4, %rax
    jmp .update_vec_loop
.update_vec_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
.update_scalar_loop:
    cmpq %rcx, %rax
    jge .update_scalar_done
    vmovsd (%rdi,%rax,8), %xmm0      /* x */
    vmovsd (%rsi,%rax,8), %xmm2      /* p */
    vfmadd231sd %xmm3, %xmm2, %xmm0
    vmovsd %xmm0, (%rdi,%rax,8)

    vmovsd (%rdx,%rax,8), %xmm0      /* r */
    vmovsd (%r8,%rax,8), %xmm2       /* q */
    vfnmadd231sd %xmm3, %xmm2, %xmm0
    vmovsd %xmm0, (%rdx,%rax,8)
    vmulsd %xmm0, %xmm0, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    incq %rax
    jmp .update_scalar_loop
.update_scalar_done:
    /* xmm1 = rr_new */

    vmovsd 56(%rsp), %xmm6   /* old rr */
    vdivsd %xmm6, %xmm1, %xmm7              /* beta = rr_new/rr */
    vmovsd %xmm1, 56(%rsp)    /* store rr = rr_new */

    /* p = r + beta*p */
    movq 24(%rsp), %rdi       /* r */
    movq 32(%rsp), %rsi       /* p */
    movq 48(%rsp), %rcx       /* n */
    vbroadcastsd %xmm7, %ymm4
    xorq %rax, %rax
    movq %rcx, %r10
    andq $-4, %r10
.p_vec_loop:
    cmpq %r10, %rax
    jge .p_vec_done
    vmovupd (%rdi,%rax,8), %ymm0      /* r */
    vmovupd (%rsi,%rax,8), %ymm2      /* p */
    vfmadd231pd %ymm4, %ymm2, %ymm0     /* r + beta*p */
    vmovupd %ymm0, (%rsi,%rax,8)
    addq $4, %rax
    jmp .p_vec_loop
.p_vec_done:
.p_scalar_loop:
    cmpq %rcx, %rax
    jge .p_scalar_done
    vmovsd (%rdi,%rax,8), %xmm0
    vmovsd (%rsi,%rax,8), %xmm2
    vfmadd231sd %xmm7, %xmm2, %xmm0
    vmovsd %xmm0, (%rsi,%rax,8)
    incq %rax
    jmp .p_scalar_loop
.p_scalar_done:

    incq %r9
    jmp .iter_loop
.iter_done:

    /* return rr */
    vmovsd 56(%rsp), %xmm0

    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size cg, .-cg
