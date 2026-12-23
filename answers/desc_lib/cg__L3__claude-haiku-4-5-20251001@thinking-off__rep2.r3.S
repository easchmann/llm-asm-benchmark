.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work */
    mov 16(%rbp), %r10      /* r10 = work */
    
    /* Calculate grid size n = nx*ny*nz */
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r11          /* r11 = n */
    
    /* work arrays: r, p, Ap (each n doubles) */
    mov %r10, %r12          /* r12 = r */
    mov %r11, %rax
    shl $3, %rax            /* rax = n*8 */
    lea (%r10,%rax,1), %r13 /* r13 = p */
    lea (%r13,%rax,1), %r14 /* r14 = Ap */
    
    /* Save parameters */
    mov %rdi, -8(%rbp)      /* nx */
    mov %rsi, -16(%rbp)     /* ny */
    mov %rdx, -24(%rbp)     /* nz */
    mov %rcx, -32(%rbp)     /* iters */
    mov %r8, -40(%rbp)      /* b */
    mov %r9, -48(%rbp)      /* x */
    mov %r11, -56(%rbp)     /* n */
    mov %r12, -64(%rbp)     /* r (for cleanup) */
    
    test %rcx, %rcx
    jz .compute_final_norm
    
    /* Compute initial residual r = b - A*x, p = r */
    xor %r15, %r15
.init_r_loop:
    cmp %r15, %r11
    jge .init_r_done
    
    /* Compute Ax at index r15 */
    mov -48(%rbp), %rax     /* x */
    movsd (%rax,%r15,8), %xmm0
    mulsd $6.0, %xmm0       /* 6*x[idx] */
    
    /* Subtract neighbors */
    mov %r15, %rcx
    mov -16(%rbp), %rbx
    imul -24(%rbp), %rbx    /* ny*nz */
    
    /* Check i-1 neighbor (idx >= ny*nz) */
    cmp %rbx, %rcx
    jl .skip_im1
    mov %rcx, %rax
    sub %rbx, %rax
    movsd (%rax,-48(%rbp),%r8,8), %xmm1
    mov -48(%rbp), %rax
    movsd (%rax,%r8,8), %xmm1
    lea (%rcx,-48(%rbp)), %rax
    mov -48(%rbp), %rax
    mov %rcx, %rdx
    sub %rbx, %rdx
    movsd (%rax,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_im1:
    
    /* Check i+1 neighbor */
    mov %rcx, %rax
    add %rbx, %rax
    mov -56(%rbp), %rdx
    cmp %rax, %rdx
    jle .skip_ip1
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip1:
    
    /* Check j-1 neighbor (idx mod (ny*nz) >= nz) */
    mov -24(%rbp), %rbx
    mov %rcx, %rax
    xor %rdx, %rdx
    mov -16(%rbp), %rsi
    imul -24(%rbp), %rsi
    mov %rsi, %rdx
    mov %rcx, %rax
    div %rdx
    mov %rax, %rsi
    mov %rdx, %rax          /* remainder = j*nz + k */
    
    cmp %rbx, %rax
    jl .skip_jm1
    mov %rcx, %rax
    sub %rbx, %rax
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm1:
    
    /* Check j+1 neighbor */
    mov %rcx, %rax
    add %rbx, %rax
    mov -56(%rbp), %rdx
    cmp %rax, %rdx
    jle .skip_jp1
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp1:
    
    /* Check k-1 neighbor */
    mov %rcx, %rax
    test %rax, %rax
    jz .skip_km1
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    mov %rcx, %rax
    dec %rax
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_km1:
    
    /* Check k+1 neighbor */
    mov %rcx, %rax
    inc %rax
    mov -56(%rbp), %rdx
    cmp %rax, %rdx
    jle .skip_kp1
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp1:
    
    /* r[idx] = b[idx] - A*x[idx] */
    mov -40(%rbp), %rax
    movsd (%rax,%r15,8), %xmm1
    subsd %xmm0, %xmm1
    mov -64(%rbp), %rax
    movsd %xmm1, (%rax,%r15,8)
    mov %r13, %rax
    movsd %xmm1, (%rax,%r15,8)
    
    inc %r15
    jmp .init_r_loop
    
.init_r_done:
    /* Main CG loop */
    xor %rbx, %rbx          /* iteration counter */
    
.iter_start:
    mov -32(%rbp), %rcx
    cmp %rbx, %rcx
    jge .compute_final_norm
    
    /* Compute r.r and p.Ap */
    xorpd %xmm4, %xmm4      /* rr_old */
    xorpd %xmm5, %xmm5      /* pAp */
    xor %r15, %r15
    
.compute_dots_loop:
    cmp %r15, %r11
    jge .compute_dots_done
    
    movsd (%r12,%r15,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm4
    
    inc %r15
    jmp .compute_dots_loop
    
.compute_dots_done:
    /* Compute A*p and p.(A*p) */
    xor %r15, %r15
    
.compute_Ap_loop:
    cmp %r15, %r11
    jge .compute_Ap_done
    
    /* Compute Ap at index r15 */
    mov -48(%rbp), %rax
    movsd (%r13,%r15,8), %xmm0
    mulsd $6.0, %xmm0
    
    mov %r15, %rcx
    mov -16(%rbp), %rbx
    imul -24(%rbp), %rbx
    
    cmp %rbx, %rcx
    jl .Ap_skip_im1
    mov %rcx, %rax
    sub %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_im1:
    
    mov %rcx, %rax
    add %rbx, %rax
    mov -56(%rbp), %rdx
    cmp %rax, %rdx
    jle .Ap_skip_ip1
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_ip1:
    
    mov -24(%rbp), %rbx
    mov %rcx, %rax
    cmp %rbx, %rax
    jl .Ap_skip_jm1
    mov %rcx, %rax
    sub %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_jm1:
    
    mov %rcx, %rax
    add %rbx, %rax
    mov -56(%rbp), %rdx
    cmp %rax, %rdx
    jle .Ap_skip_jp1
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_jp1:
    
    mov %rcx, %rax
    test %rax, %rax
    jz .Ap_skip_km1
    mov %rcx, %rax
    dec %rax
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_km1:
    
    mov %rcx, %rax
    inc %rax
    mov -56(%rbp), %rdx
    cmp %rax, %rdx
    jle .Ap_skip_kp1
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_kp1:
    
    movsd %xmm0, (%r14,%r15,8)
    movsd (%r13,%r15,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm5
    
    inc %r15
    jmp .compute_Ap_loop
    
.compute_Ap_done:
    /* alpha = r.r / p.Ap */
    movsd %xmm4, %xmm0
    divsd %xmm5, %xmm0     /* xmm0 = alpha */
    
    /* x += alpha*p, r -= alpha*Ap */
    xor %r15, %r15
    
.update_loop:
    cmp %r15, %r11
    jge .update_done
    
    mov -48(%rbp), %rax
    movsd (%rax,%r15,8), %xmm1
    movsd (%r13,%r15,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rax,%r15,8)
    
    movsd (%r12,%r15,8), %xmm1
    movsd (%r14,%r15,8), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, (%r12,%r15,8)
    
    inc %r15
    jmp .update_loop
    
.update_done:
    /* Compute new r.r for beta */
    xorpd %xmm6, %xmm6
    xor %r15, %r15
    
.compute_rr_new_loop:
    cmp %r15, %r11
    jge .compute_rr_new_done
    
    movsd (%r12,%r15,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm6
    
    inc %r15
    jmp .compute_rr_new_loop
    
.compute_rr_new_done:
    /* beta = r_new.r_new / r_old.r_old */
    movsd %xmm6, %xmm1
    divsd %xmm4, %xmm1     /* xmm1 = beta */
    
    /* p = r + beta*p */
    xor %r15, %r15
    
.update_p_loop:
    cmp %r15, %r11
    jge .update_p_done
    
    movsd (%r12,%r15,8), %xmm2
    movsd (%r13,%r15,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r13,%r15,8)
    
    inc %r15
    jmp .update_p_loop
    
.update_p_done:
    inc %rbx
    jmp .iter_start
    
.compute_final_norm:
    xorpd %xmm0, %xmm0
    xor %r15, %r15
    
.final_norm_loop:
    cmp %r15, %r11
    jge .final_norm_done
    
    movsd (%r12,%r15,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r15
    jmp .final_norm_loop
    
.final_norm_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
