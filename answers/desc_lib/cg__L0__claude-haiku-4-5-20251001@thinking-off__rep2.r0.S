/* x86-64 assembly implementation of conjugate gradient solver */

.globl cg

/* Function: cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 * rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x, rsp+8 = work
 * Returns: double rr in xmm0
 */

.text
cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    /* Save parameters */
    mov %rdi, %r12              /* r12 = nx */
    mov %rsi, %r13              /* r13 = ny */
    mov %rdx, %r14              /* r14 = nz */
    mov %rcx, %r15              /* r15 = iters */
    mov %r8, %rbx               /* rbx = b */
    mov %r9, -8(%rbp)           /* save x pointer */
    mov 16(%rbp), %rax          /* rax = work pointer */
    mov %rax, -16(%rbp)         /* save work pointer */
    
    /* Calculate n = nx * ny * nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -24(%rbp)         /* save n */
    
    /* r = work, p = work + n, q = work + 2*n */
    mov -16(%rbp), %rax
    mov %rax, -32(%rbp)         /* r pointer */
    mov -24(%rbp), %rcx
    lea (%rax,%rcx,8), %rbx
    mov %rbx, -40(%rbp)         /* p pointer */
    lea (%rax,%rcx,16), %rcx
    mov %rcx, -48(%rbp)         /* q pointer */
    
    /* apply(nx, ny, nz, x, q) - first call */
    mov -8(%rbp), %rsi          /* x */
    mov -48(%rbp), %rdi         /* q output */
    call apply_routine
    
    /* Initialize r[i] = b[i] - q[i], p[i] = r[i] */
    mov -24(%rbp), %rcx
    mov -32(%rbp), %rax         /* r */
    mov -48(%rbp), %rbx         /* q */
    mov -8(%rbp), %r8           /* x base for b offset (reuse) */
    
    xor %r9, %r9                /* i = 0 */
    cmp $0, %rcx
    je .L_init_done
    
.L_init_loop:
    mov (%rbx,%r9,8), %xmm0     /* q[i] */
    mov (%r8,%r9,8), %xmm1      /* this is actually b[i] from original */
    
    /* Need to access b array properly */
    mov 16(%rbp), %r10          /* back to work */
    mov -24(%rbp), %r11
    mov (%rbx,%r9,8), %xmm0     /* q[i] */
    
    /* Get b properly */
    lea 0(%rbx), %rsi           /* we need b, not this position */
    
    /* Recalculate with proper register usage */
    jmp .L_init_start
    
.L_init_start:
    xor %r9, %r9
    
.L_init_loop_real:
    cmp %rcx, %r9
    jge .L_init_done
    
    movsd (%rbx,%r9,8), %xmm0   /* b[i] */
    mov -48(%rbp), %rsi
    movsd (%rsi,%r9,8), %xmm1   /* q[i] */
    subsd %xmm1, %xmm0          /* b[i] - q[i] */
    
    mov -32(%rbp), %rsi
    movsd %xmm0, (%rsi,%r9,8)   /* r[i] = b[i] - q[i] */
    mov -40(%rbp), %rsi
    movsd %xmm0, (%rsi,%r9,8)   /* p[i] = r[i] */
    
    inc %r9
    jmp .L_init_loop_real
    
.L_init_done:
    /* Compute rr = dot(n, r, r) */
    mov -24(%rbp), %rcx         /* n */
    mov -32(%rbp), %rsi         /* r */
    mov -32(%rbp), %rdi         /* r again */
    call dot_routine
    movsd %xmm0, -56(%rbp)      /* save rr */
    
    /* Main iteration loop */
    xor %r10, %r10              /* it = 0 */
    
.L_iter_loop:
    cmp %r15, %r10
    jge .L_iter_done
    
    /* apply(nx, ny, nz, p, q) */
    mov -40(%rbp), %rsi         /* p */
    mov -48(%rbp), %rdi         /* q */
    call apply_routine
    
    /* alpha = rr / dot(n, p, q) */
    mov -24(%rbp), %rcx         /* n */
    mov -40(%rbp), %rsi         /* p */
    mov -48(%rbp), %rdi         /* q */
    call dot_routine
    movsd -56(%rbp), %xmm1      /* rr */
    divsd %xmm0, %xmm1          /* alpha = rr / dot(...) */
    movsd %xmm1, -64(%rbp)      /* save alpha */
    
    /* Update x[i], r[i] */
    xor %r9, %r9
    mov -24(%rbp), %rcx
    
.L_update_loop:
    cmp %rcx, %r9
    jge .L_update_done
    
    mov -8(%rbp), %rsi          /* x */
    movsd (%rsi,%r9,8), %xmm0
    mov -40(%rbp), %rdi         /* p */
    movsd (%rdi,%r9,8), %xmm1
    movsd -64(%rbp), %xmm2      /* alpha */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%r9,8)   /* x[i] += alpha * p[i] */
    
    mov -32(%rbp), %rsi         /* r */
    movsd (%rsi,%r9,8), %xmm0
    mov -48(%rbp), %rdi         /* q */
    movsd (%rdi,%r9,8), %xmm1
    movsd -64(%rbp), %xmm2      /* alpha */
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%r9,8)   /* r[i] -= alpha * q[i] */
    
    inc %r9
    jmp .L_update_loop
    
.L_update_done:
    /* rr_new = dot(n, r, r) */
    mov -24(%rbp), %rcx
    mov -32(%rbp), %rsi
    mov -32(%rbp), %rdi
    call dot_routine
    movsd %xmm0, -56(%rbp)      /* rr = rr_new */
    
    inc %r10
    jmp .L_iter_loop
    
.L_iter_done:
    movsd -56(%rbp), %xmm0      /* return rr */
    
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* apply routine: rsi = u input, rdi = v output */
apply_routine:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    sub $32, %rsp
    
    mov %rsi, -8(%rbp)          /* u */
    mov %rdi, -16(%rbp)         /* v */
    
    xor %r8, %r8                /* i = 0 */
    
.L_apply_i:
    cmp %r12, %r8
    jge .L_apply_done
    
    xor %r9, %r9                /* j = 0 */
    
.L_apply_j:
    cmp %r13, %r9
    jge .L_apply_i_next
    
    xor %r10, %r10              /* k = 0 */
    
.L_apply_k:
    cmp %r14, %r10
    jge .L_apply_j_next
    
    /* c = (i * ny + j) * nz + k */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    
    mov -8(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm0  /* u[c] */
    mulsd .LC6, %xmm0           /* 6.0 * u[c] */
    movsd %xmm0, -24(%rbp)      /* s = 6.0 * u[c] */
    
    /* if (i > 0) s -= u[c - ny*nz] */
    cmp $0, %r8
    je .L_apply_k_i_skip
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    
    mov %r13, %rbx
    imul %r14, %rbx             /* ny * nz */
    sub %rbx, %rax
    
    mov -8(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm1
    movsd -24(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)
    
.L_apply_k_i_skip:
    /* if (i < nx - 1) s -= u[c + ny*nz] */
    mov %r8, %rax
    add $1, %rax
    cmp %r12, %rax
    jge .L_apply_k_i_plus_skip
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    
    mov %r13, %rbx
    imul %r14, %rbx
    add %rbx, %rax
    
    mov -8(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm1
    movsd -24(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)
    
.L_apply_k_i_plus_skip:
    /* if (j > 0) s -= u[c - nz] */
    cmp $0, %r9
    je .L_apply_k_j_skip
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    sub %r14, %rax
    
    mov -8(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm1
    movsd -24(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)
    
.L_apply_k_j_skip:
    /* if (j < ny - 1) s -= u[c + nz] */
    mov %r9, %rax
    add $1, %rax
    cmp %r13, %rax
    jge .L_apply_k_j_plus_skip
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    add %r14, %rax
    
    mov -8(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm1
    movsd -24(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)
    
.L_apply_k_j_plus_skip:
    /* if (k > 0) s -= u[c - 1] */
    cmp $0, %r10
    je .L_apply_k_k_skip
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    sub $1, %rax
    
    mov -8(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm1
    movsd -24(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)
    
.L_apply_k_k_skip:
    /* if (k < nz - 1) s -= u[c + 1] */
    mov %r10, %rax
    add $1, %rax
    cmp %r14, %rax
    jge .L_apply_k_k_plus_skip
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    add $1, %rax
    
    mov -8(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm1
    movsd -24(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)
    
.L_apply_k_k_plus_skip:
    /* v[c] = s */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    
    mov -16(%rbp), %rbx
    movsd -24(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    
    inc %r10
    jmp .L_apply_k
    
.L_apply_j_next:
    inc %r9
    jmp .L_apply_j
    
.L_apply_i_next:
    inc %r8
    jmp .L_apply_i
    
.L_apply_done:
    add $32, %rsp
    pop %rbx
    pop %rbp
    ret

/* dot routine: rcx = n, rsi = a, rdi = b */
/* Returns: xmm0 = dot product */
dot_routine:
    push %rbp
    mov %rsp, %rbp
    
    xorpd %xmm0, %xmm0          /* s = 0.0 */
    xor %r8, %r8                /* i = 0 */
    
.L_dot_loop:
    cmp %rcx, %r8
    jge .L_dot_done
    
    movsd (%rsi,%r8,8), %xmm1   /* a[i] */
    movsd (%rdi,%r8,8), %xmm2   /* b[i] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .L_dot_loop
    
.L_dot_done:
    pop %rbp
    ret

.section .rodata
.LC6:
    .double 6.0
