/*
 * x86-64 Assembly implementation of Conjugate Gradient solver
 * Function: double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 */

.globl cg
.text
.align 16

cg:
    /* Arguments (System V AMD64 ABI):
     * rdi = nx
     * rsi = ny
     * rdx = nz
     * rcx = iters
     * r8  = b (const double *)
     * r9  = x (double *)
     * rsp+8 = work (double *)
     */
    
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp           /* local variables */
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12           /* nx */
    mov %rsi, %r13           /* ny */
    mov %rdx, %r14           /* nz */
    mov %rcx, %r15           /* iters */
    mov %r8, %rbx            /* b */
    mov %r9, %r10            /* x */
    mov 16(%rbp), %r11       /* work */
    
    /* Calculate grid size: n = nx * ny * nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)       /* n (grid size) */
    
    /* work layout:
     * work[0..n-1] = r (residual)
     * work[n..2n-1] = q (temp)
     * work[2n..3n-1] = p (search direction)
     */
    
    /* q_ptr = work + n*8 (in bytes) */
    mov %rax, %rcx
    shl $3, %rcx             /* n * 8 */
    mov %r11, -16(%rbp)      /* r_ptr = work */
    mov %r11, %rax
    add %rcx, %rax           /* q_ptr = work + n*8 */
    mov %rax, -24(%rbp)
    
    /* p_ptr = work + 2*n*8 (in bytes) */
    shl $1, %rcx             /* 2*n*8 */
    mov %r11, %rax
    add %rcx, %rax           /* p_ptr = work + 2*n*8 */
    mov %rax, -32(%rbp)
    
    /* Reload n for calculations */
    mov -8(%rbp), %rax
    
    /* Compute A(x) into q */
    mov %r10, %rdi           /* input: x */
    mov -24(%rbp), %rsi      /* output: q_ptr */
    mov %r12, %rdx           /* nx */
    mov %r13, %rcx           /* ny */
    mov %r14, %r8            /* nz */
    call apply_stencil
    
    /* r = b - A(x): compute residual */
    mov -8(%rbp), %rcx       /* n */
    mov %rbx, %rsi           /* b */
    mov -16(%rbp), %rdi      /* r_ptr */
    mov -24(%rbp), %rdx      /* q_ptr (temp A(x)) */
    
    xor %r8, %r8
.L_init_r:
    cmp %rcx, %r8
    jge .L_init_r_done
    vmovsd (%rsi,%r8,8), %xmm0
    vmovsd (%rdx,%r8,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r8,8)
    inc %r8
    jmp .L_init_r
    
.L_init_r_done:
    /* p = r */
    mov -8(%rbp), %rcx       /* n */
    mov -16(%rbp), %rdi      /* r_ptr */
    mov -32(%rbp), %rdx      /* p_ptr */
    xor %r8, %r8
.L_init_p:
    cmp %rcx, %r8
    jge .L_init_p_done
    vmovsd (%rdi,%r8,8), %xmm0
    vmovsd %xmm0, (%rdx,%r8,8)
    inc %r8
    jmp .L_init_p
    
.L_init_p_done:
    /* rr = r.r */
    mov -8(%rbp), %rcx       /* n */
    mov -16(%rbp), %rdi      /* r_ptr */
    mov -16(%rbp), %rsi      /* r_ptr */
    call dot_product_custom  /* result in xmm0 */
    vmovsd %xmm0, -40(%rbp)  /* rr */
    
    xor %r8, %r8             /* iteration counter */
    
.L_iter_loop:
    cmp %r15, %r8
    jge .L_iter_done
    
    /* q = A(p) */
    mov -32(%rbp), %rdi      /* p_ptr */
    mov -24(%rbp), %rsi      /* q_ptr */
    mov %r12, %rdx           /* nx */
    mov %r13, %rcx           /* ny */
    mov %r14, %r9            /* nz */
    call apply_stencil
    
    /* alpha = rr / (p.q) */
    /* Compute p.q */
    mov -8(%rbp), %rcx       /* n */
    mov -32(%rbp), %rdi      /* p_ptr */
    mov -24(%rbp), %rsi      /* q_ptr */
    call dot_product_custom  /* result in xmm0 */
    vmovsd -40(%rbp), %xmm1  /* rr */
    vdivsd %xmm0, %xmm1, %xmm0 /* alpha = rr / (p.q) */
    vmovsd %xmm0, -48(%rbp)  /* alpha */
    
    /* x = x + alpha*p */
    mov -8(%rbp), %rcx
    mov %r10, %rdi           /* x_ptr */
    mov -32(%rbp), %rsi      /* p_ptr */
    vmovsd -48(%rbp), %xmm1  /* alpha */
    xor %r8, %r8
.L_update_x:
    cmp %rcx, %r8
    jge .L_update_x_done
    vmovsd (%rdi,%r8,8), %xmm0
    vmovsd (%rsi,%r8,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r8,8)
    inc %r8
    jmp .L_update_x
    
.L_update_x_done:
    /* r = r - alpha*q */
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rdi      /* r_ptr */
    mov -24(%rbp), %rsi      /* q_ptr */
    vmovsd -48(%rbp), %xmm1  /* alpha */
    xor %r8, %r8
.L_update_r:
    cmp %rcx, %r8
    jge .L_update_r_done
    vmovsd (%rdi,%r8,8), %xmm0
    vmovsd (%rsi,%r8,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vsubsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r8,8)
    inc %r8
    jmp .L_update_r
    
.L_update_r_done:
    /* rr_new = r.r */
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rdi      /* r_ptr */
    mov -16(%rbp), %rsi      /* r_ptr */
    call dot_product_custom
    vmovsd %xmm0, -56(%rbp)  /* rr_new */
    
    /* p = r + (rr_new/rr)*p */
    vmovsd -56(%rbp), %xmm0  /* rr_new */
    vmovsd -40(%rbp), %xmm1  /* rr */
    vdivsd %xmm1, %xmm0, %xmm0 /* rr_new/rr */
    vmovsd %xmm0, -64(%rbp)  /* beta */
    
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rdi      /* r_ptr */
    mov -32(%rbp), %rsi      /* p_ptr */
    vmovsd -64(%rbp), %xmm1  /* beta */
    xor %r8, %r8
.L_update_p:
    cmp %rcx, %r8
    jge .L_update_p_done
    vmovsd (%rsi,%r8,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd (%rdi,%r8,8), %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%r8,8)
    inc %r8
    jmp .L_update_p
    
.L_update_p_done:
    /* rr = rr_new */
    vmovsd -56(%rbp), %xmm0
    vmovsd %xmm0, -40(%rbp)
    
    inc %r8
    jmp .L_iter_loop
    
.L_iter_done:
    vmovsd -40(%rbp), %xmm0  /* return rr */
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret

/* Helper: apply 3D stencil operator
 * rdi = input grid (x)
 * rsi = output grid (y)
 * rdx = nx
 * rcx = ny
 * r8 = nz
 */
apply_stencil:
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    push %rbx
    push %r9
    push %r10
    push %r11
    
    /* Load constant 6.0 into memory and then register */
    movsd .LC0(%rip), %xmm3  /* Load 6.0 */
    
    mov %rdx, %r9           /* nx */
    mov %rcx, %r10          /* ny */
    mov %r8, %r11           /* nz */
    
    xor %rbx, %rbx          /* i counter */
.L_i_loop:
    cmp %r9, %rbx
    jge .L_i_done
    
    xor %rcx, %rcx          /* j counter */
.L_j_loop:
    cmp %r10, %rcx
    jge .L_j_done
    
    xor %rdx, %rdx          /* k counter */
.L_k_loop:
    cmp %r11, %rdx
    jge .L_k_done
    
    /* Compute stencil at (i,j,k) */
    mov %rbx, %rax          /* i */
    imul %r10, %rax
    add %rcx, %rax          /* i*ny + j */
    imul %r11, %rax
    add %rdx, %rax          /* (i*ny+j)*nz + k */
    
    vmovsd (%rdi,%rax,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0 /* 6*u[i,j,k] */
    
    /* Subtract u[i-1,j,k] if i > 0 */
    cmp $0, %rbx
    je .L_skip_im1
    mov %rbx, %r8
    dec %r8
    imul %r10, %r8
    add %rcx, %r8
    imul %r11, %r8
    add %rdx, %r8
    vmovsd (%rdi,%r8,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_skip_im1:
    
    /* Subtract u[i+1,j,k] if i < nx-1 */
    mov %rbx, %r8
    inc %r8
    cmp %r9, %r8
    jge .L_skip_ip1
    imul %r10, %r8
    add %rcx, %r8
    imul %r11, %r8
    add %rdx, %r8
    vmovsd (%rdi,%r8,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_skip_ip1:
    
    /* Subtract u[i,j-1,k] if j > 0 */
    cmp $0, %rcx
    je .L_skip_jm1
    mov %rbx, %r8
    imul %r10, %r8
    mov %rcx, %r12
    dec %r12
    add %r12, %r8
    imul %r11, %r8
    add %rdx, %r8
    vmovsd (%rdi,%r8,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_skip_jm1:
    
    /* Subtract u[i,j+1,k] if j < ny-1 */
    mov %rcx, %r8
    inc %r8
    cmp %r10, %r8
    jge .L_skip_jp1
    mov %rbx, %r12
    imul %r10, %r12
    add %r8, %r12
    imul %r11, %r12
    add %rdx, %r12
    vmovsd (%rdi,%r12,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_skip_jp1:
    
    /* Subtract u[i,j,k-1] if k > 0 */
    cmp $0, %rdx
    je .L_skip_km1
    mov %rbx, %r8
    imul %r10, %r8
    add %rcx, %r8
    imul %r11, %r8
    mov %rdx, %r12
    dec %r12
    add %r12, %r8
    vmovsd (%rdi,%r8,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_skip_km1:
    
    /* Subtract u[i,j,k+1] if k < nz-1 */
    mov %rdx, %r8
    inc %r8
    cmp %r11, %r8
    jge .L_skip_kp1
    mov %rbx, %r12
    imul %r10, %r12
    add %rcx, %r12
    imul %r11, %r12
    add %r8, %r12
    vmovsd (%rdi,%r12,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.L_skip_kp1:
    
    /* Store result */
    mov %rbx, %r8
    imul %r10, %r8
    add %rcx, %r8
    imul %r11, %r8
    add %rdx, %r8
    vmovsd %xmm0, (%rsi,%r8,8)
    
    inc %rdx
    jmp .L_k_loop
    
.L_k_done:
    inc %rcx
    jmp .L_j_loop
    
.L_j_done:
    inc %rbx
    jmp .L_i_loop
    
.L_i_done:
    pop %r11
    pop %r10
    pop %r9
    pop %rbx
    add $16, %rsp
    pop %rbp
    ret

/* Helper: dot product
 * rcx = n, rdi = a, rsi = b
 * Returns result in xmm0
 */
dot_product_custom:
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r8, %r8
.L_dot_loop:
    cmp %rcx, %r8
    jge .L_dot_done
    vmovsd (%rdi,%r8,8), %xmm1
    vmovsd (%rsi,%r8,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r8
    jmp .L_dot_loop
.L_dot_done:
    ret

.section .rodata
.align 8
.LC0:
    .double 6.0
