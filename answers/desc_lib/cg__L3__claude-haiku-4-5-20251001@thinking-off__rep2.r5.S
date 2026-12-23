.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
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
    
    /* Save parameters on stack */
    mov %rdi, -8(%rbp)      /* nx */
    mov %rsi, -16(%rbp)     /* ny */
    mov %rdx, -24(%rbp)     /* nz */
    mov %rcx, -32(%rbp)     /* iters */
    mov %r8, -40(%rbp)      /* b */
    mov %r9, -48(%rbp)      /* x */
    mov %r11, -56(%rbp)     /* n */
    
    /* Compute ny*nz and store */
    mov %rsi, %rax
    imul %rdx, %rax
    mov %rax, -64(%rbp)     /* ny*nz */
    
    /* Constant 6.0 */
    movsd .LC0(%rip), %xmm7
    
    /* Compute initial residual r = b - A*x, p = r */
    xor %r15, %r15
.init_r_loop:
    cmp %r15, %r11
    jge .init_r_done
    
    /* Compute Ax at index r15 */
    mov -48(%rbp), %rax     /* x */
    movsd (%rax,%r15,8), %xmm0
    mulsd %xmm7, %xmm0      /* 6*x[idx] */
    
    /* Extract coordinates */
    mov %r15, %rcx          /* rcx = idx */
    mov -24(%rbp), %rbx     /* rbx = nz */
    mov %rcx, %rax
    cqo
    idiv %rbx               /* rax = idx/nz, rdx = idx%nz (k) */
    mov %rdx, -72(%rbp)     /* k */
    
    mov %rax, %rcx          /* rcx = idx/nz */
    mov -16(%rbp), %rbx     /* rbx = ny */
    mov %rcx, %rax
    cqo
    idiv %rbx               /* rax = (idx/nz)/ny (i), rdx = (idx/nz)%ny (j) */
    mov %rdx, -80(%rbp)     /* j */
    mov %rax, %rcx          /* rcx = i */
    
    mov -64(%rbp), %rbx     /* rbx = ny*nz */
    
    /* Check i-1 neighbor (i > 0) */
    test %rcx, %rcx
    jz .skip_im1
    mov %r15, %rax
    sub %rbx, %rax
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_im1:
    
    /* Check i+1 neighbor (i < nx-1) */
    mov %rcx, %rax
    inc %rax
    cmp -8(%rbp), %rax
    jge .skip_ip1
    mov %r15, %rax
    add %rbx, %rax
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip1:
    
    /* Check j-1 neighbor (j > 0) */
    mov -80(%rbp), %rax
    test %rax, %rax
    jz .skip_jm1
    mov -24(%rbp), %rbx     /* rbx = nz */
    mov %r15, %rax
    sub %rbx, %rax
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm1:
    
    /* Check j+1 neighbor (j < ny-1) */
    mov -80(%rbp), %rax
    inc %rax
    cmp -16(%rbp), %rax
    jge .skip_jp1
    mov -24(%rbp), %rbx     /* rbx = nz */
    mov %r15, %rax
    add %rbx, %rax
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp1:
    
    /* Check k-1 neighbor (k > 0) */
    mov -72(%rbp), %rax
    test %rax, %rax
    jz .skip_km1
    mov %r15, %rax
    dec %rax
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_km1:
    
    /* Check k+1 neighbor (k < nz-1) */
    mov -72(%rbp), %rax
    inc %rax
    cmp -24(%rbp), %rax
    jge .skip_kp1
    mov %r15, %rax
    inc %rax
    mov -48(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp1:
    
    /* r[idx] = b[idx] - A*x[idx], p[idx] = r[idx] */
    mov -40(%rbp), %rax
    movsd (%rax,%r15,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r12,%r15,8)
    movsd %xmm1, (%r13,%r15,8)
    
    inc %r15
    jmp .init_r_loop
    
.init_r_done:
    /* Compute initial r.r for return value */
    xorpd %xmm4, %xmm4
    xor %r15, %r15
    
.compute_initial_rr:
    cmp %r15, %r11
    jge .compute_initial_rr_done
    
    movsd (%r12,%r15,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm4
    
    inc %r15
    jmp .compute_initial_rr
    
.compute_initial_rr_done:
    /* Save initial r.r */
    movsd %xmm4, -88(%rbp)
    
    /* Check if iters == 0 */
    mov -32(%rbp), %rcx
    test %rcx, %rcx
    jz .return_final
    
    /* Main CG loop */
    xor %rbx, %rbx          /* iteration counter */
    
.iter_start:
    mov -32(%rbp), %rcx
    cmp %rbx, %rcx
    jge .return_final
    
    /* Compute r.r */
    xorpd %xmm4, %xmm4      /* rr_old */
    xor %r15, %r15
    
.compute_rr_loop:
    cmp %r15, %r11
    jge .compute_rr_done
    
    movsd (%r12,%r15,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm4
    
    inc %r15
    jmp .compute_rr_loop
    
.compute_rr_done:
    /* Compute A*p */
    xor %r15, %r15
    
.compute_Ap_loop:
    cmp %r15, %r11
    jge .compute_Ap_done
    
    /* Compute Ap at index r15 */
    movsd (%r13,%r15,8), %xmm0
    mulsd %xmm7, %xmm0      /* 6*p[idx] */
    
    /* Extract coordinates */
    mov %r15, %rcx
    mov -24(%rbp), %rax
    mov %rcx, %rdx
    cqo
    idiv %rax
    mov %rdx, -72(%rbp)     /* k */
    
    mov %rcx, %rax
    mov -24(%rbp), %rdx
    cqo
    idiv %rdx
    mov %rax, %rcx
    mov -16(%rbp), %rax
    mov %rcx, %rdx
    cqo
    idiv %rax
    mov %rdx, -80(%rbp)     /* j */
    mov %rax, %rcx          /* i */
    
    mov -64(%rbp), %rax     /* ny*nz */
    
    /* i-1 */
    test %rcx, %rcx
    jz .Ap_skip_im1
    mov %r15, %rdx
    sub %rax, %rdx
    movsd (%r13,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_im1:
    
    /* i+1 */
    mov %rcx, %rdx
    inc %rdx
    cmp -8(%rbp), %rdx
    jge .Ap_skip_ip1
    mov %r15, %rdx
    add %rax, %rdx
    movsd (%r13,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_ip1:
    
    /* j-1 */
    mov -80(%rbp), %rdx
    test %rdx, %rdx
    jz .Ap_skip_jm1
    mov -24(%rbp), %rdx
    mov %r15, %rax
    sub %rdx, %rax
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_jm1:
    
    /* j+1 */
    mov -80(%rbp), %rax
    inc %rax
    cmp -16(%rbp), %rax
    jge .Ap_skip_jp1
    mov -24(%rbp), %rax
    mov %r15, %rdx
    add %rax, %rdx
    movsd (%r13,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_jp1:
    
    /* k-1 */
    mov -72(%rbp), %rax
    test %rax, %rax
    jz .Ap_skip_km1
    mov %r15, %rax
    dec %rax
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_km1:
    
    /* k+1 */
    mov -72(%rbp), %rax
    inc %rax
    cmp -24(%rbp), %rax
    jge .Ap_skip_kp1
    mov %r15, %rax
    inc %rax
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Ap_skip_kp1:
    
    movsd %xmm0, (%r14,%r15,8)
    
    inc %r15
    jmp .compute_Ap_loop
    
.compute_Ap_done:
    /* Compute p.(A*p) */
    xorpd %xmm5, %xmm5
    xor %r15, %r15
    
.compute_pAp_loop:
    cmp %r15, %r11
    jge .compute_pAp_done
    
    movsd (%r13,%r15,8), %xmm1
    movsd (%r14,%r15,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm5
    
    inc %r15
    jmp .compute_pAp_loop
    
.compute_pAp_done:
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
    
.return_final:
    /* Compute final r.r */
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

.section .rodata
.align 8
.LC0:
    .double 6.0
