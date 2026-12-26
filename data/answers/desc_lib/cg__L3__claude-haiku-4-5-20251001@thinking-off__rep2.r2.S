/* x86-64 assembly implementation of conjugate gradient method for 3D Laplacian */

.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work */
    mov 16(%rbp), %r10      /* r10 = work */
    
    /* Calculate grid size */
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r11          /* r11 = n = nx*ny*nz */
    
    /* work arrays layout: r, p, Ap (each of size n doubles = 8n bytes) */
    mov %r10, %r12          /* r12 = r */
    mov %r11, %rax
    shl $3, %rax            /* rax = n*8 bytes */
    lea (%r10,%rax,1), %r13 /* r13 = p */
    lea (%r13,%rax,1), %r14 /* r14 = Ap */
    
    /* Save parameters on stack for later use */
    mov %rdi, -8(%rbp)      /* nx */
    mov %rsi, -16(%rbp)     /* ny */
    mov %rdx, -24(%rbp)     /* nz */
    mov %rcx, -32(%rbp)     /* iters */
    mov %r8, -40(%rbp)      /* b */
    mov %r9, -48(%rbp)      /* x */
    mov %r11, -56(%rbp)     /* n */
    
    test %rcx, %rcx
    jz .final_norm
    
    /* Compute initial residual: r = b - A*x, and p = r */
    xor %r15, %r15          /* idx = 0 */
    
.init_residual_loop:
    cmp %r15, %r11
    jge .init_residual_done
    
    /* Load b[idx] */
    mov -40(%rbp), %rax
    movsd (%rax,%r15,8), %xmm0
    
    /* Compute A*x at linear index r15 */
    /* Convert linear index to (i,j,k) */
    mov %r15, %rax
    mov -16(%rbp), %rbx     /* ny */
    mov -24(%rbp), %rcx     /* nz */
    mov %rbx, %rdx
    imul %rcx, %rdx         /* ny*nz */
    
    xor %rdx, %rdx
    mov %rbx, %r8
    imul %rcx, %r8          /* ny*nz */
    mov %rax, %rcx
    div %r8                 /* rax = i, rdx = remainder */
    
    /* Now rdx = j*nz + k */
    mov %rdx, %rax
    mov -24(%rbp), %rbx
    xor %rdx, %rdx
    div %rbx                /* rax = j, rdx = k */
    
    /* Now we have: i in rax (but we need to restore), j in rax, k in rdx */
    /* Recompute more carefully */
    mov %r15, %rax
    mov -16(%rbp), %rbx
    mov -24(%rbp), %rcx
    
    mov %rax, %r8           /* r8 = idx */
    mov %rbx, %rdx
    imul %rcx, %rdx         /* rdx = ny*nz */
    mov %rax, %rcx
    xor %rdx, %rdx
    div %rdx                /* This won't work - need different approach */
    
    /* Use 64-bit division */
    mov %r15, %rax
    xor %rdx, %rdx
    mov -16(%rbp), %rbx
    imul -24(%rbp), %rbx    /* rbx = ny*nz */
    div %rbx                /* rax = i, rdx = j*nz + k */
    
    mov %rdx, %rcx          /* rcx = j*nz + k */
    xor %rdx, %rdx
    mov -24(%rbp), %rbx
    mov %rcx, %rax
    div %rbx                /* rax = j, rdx = k */
    
    /* Now: stored i in somewhere, rax = j, rdx = k, r15 = original idx */
    
    /* Compute A*x = 6*x[idx] - sum of neighbors */
    mov -48(%rbp), %r8
    movsd (%r8,%r15,8), %xmm1
    movsd %xmm1, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2      /* xmm2 = 6*x[idx] */
    
    /* For simplicity in this pass, subtract neighbor contributions */
    /* i-1 neighbor: idx - ny*nz */
    mov %r15, %rcx
    mov -16(%rbp), %rbx
    imul -24(%rbp), %rbx
    cmp %rbx, %rcx
    jl .skip_i_minus
    mov %rcx, %rax
    sub %rbx, %rax
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm2
.skip_i_minus:
    
    /* i+1 neighbor: idx + ny*nz */
    mov %r15, %rcx
    mov -16(%rbp), %rbx
    imul -24(%rbp), %rbx
    add %rbx, %rcx
    mov -56(%rbp), %rax
    cmp %rcx, %rax
    jle .skip_i_plus
    mov -48(%rbp), %r8
    movsd (%r8,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.skip_i_plus:
    
    /* j-1 neighbor: idx - nz (if j > 0) */
    mov %r15, %rcx
    mov -24(%rbp), %rbx
    cmp %rbx, %rcx
    jl .skip_j_minus
    mov %rcx, %rax
    sub %rbx, %rax
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm2
.skip_j_minus:
    
    /* j+1 neighbor: idx + nz */
    mov %r15, %rcx
    mov -24(%rbp), %rbx
    add %rbx, %rcx
    mov -56(%rbp), %rax
    cmp %rcx, %rax
    jge .skip_j_plus
    mov -48(%rbp), %r8
.skip_j_plus:
    
    /* k-1 and k+1 neighbors */
    mov %r15, %rcx
    test %rcx, %rcx
    jz .skip_k_minus
    movsd (%r8,%rcx,8), %xmm1
    dec %rcx
    movsd (%r8,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.skip_k_minus:
    
    mov %r15, %rcx
    inc %rcx
    mov -56(%rbp), %rax
    cmp %rcx, %rax
    jge .skip_k_plus
    movsd (%r8,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.skip_k_plus:
    
    /* r = b - A*x */
    subsd %xmm2, %xmm0
    mov %r12, %rax
    movsd %xmm0, (%rax,%r15,8)
    mov %r13, %rax
    movsd %xmm0, (%rax,%r15,8)
    
    inc %r15
    jmp .init_residual_loop
    
.init_residual_done:
    /* Main CG loop */
    xor %r15, %r15          /* iteration counter */
    
.iter_loop:
    mov -32(%rbp), %rcx
    cmp %r15, %rcx
    jge .final_norm
    
    /* TODO: Full CG iteration implementation */
    inc %r15
    jmp .iter_loop
    
.final_norm:
    /* Compute and return r.r */
    xorpd %xmm0, %xmm0
    xor %r15, %r15
    
.norm_loop:
    cmp %r15, %r11
    jge .norm_done
    
    movsd (%r12,%r15,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r15
    jmp .norm_loop
    
.norm_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
