/* x86-64 assembly implementation of conjugate gradient method */

.globl cg
.align 16
cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    /* rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, work at rsp+16+8 */
    mov 16(%rbp), %r10      /* work pointer */
    
    /* Compute n = nx*ny*nz */
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    
    mov %rax, %r11          /* n */
    mov %rdi, %r12          /* nx */
    mov %rsi, %r13          /* ny */
    mov %rdx, %r14          /* nz */
    mov %rcx, %r15          /* iters */
    
    test %r15, %r15
    jz .return_zero
    
    /* r = work, p = work+n, ap = work+2n */
    mov %r10, %rbx          /* rbx = r */
    lea (%r10,%r11,8), %r10 /* r10 = p */
    lea (%r10,%r11,8), %rcx /* rcx = ap */
    
    /* Initialize r = b - A*x */
    xor %rax, %rax
.init_loop:
    cmp %rax, %r11
    je .init_done
    movsd (%r8,%rax,8), %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    inc %rax
    jmp .init_loop
    
.init_done:
    /* Subtract A*x from r - compute A*x and subtract */
    xor %rax, %rax
.matvec_ax:
    cmp %rax, %r11
    je .matvec_done
    
    /* Compute element index i,j,k from rax */
    mov %rax, %rsi
    xor %rdx, %rdx
    mov %r14, %rdi          /* rdi = nz */
    div %rdi                /* rax = quotient, rdx = k */
    mov %rdx, -8(%rbp)      /* k */
    
    mov %rax, %rsi
    xor %rdx, %rdx
    mov %r13, %rdi          /* rdi = ny */
    div %rdi                /* rax = i, rdx = j */
    mov %rax, -16(%rbp)     /* i */
    mov %rdx, -24(%rbp)     /* j */
    mov %rsi, %rax          /* restore original index */
    
    /* Load A[idx]*x[idx] where A[idx] has diagonal 6 */
    movsd (%r9,%rax,8), %xmm0
    mulsd .six(%rip), %xmm0
    
    /* Subtract neighbors */
    mov -16(%rbp), %rsi     /* i */
    mov -24(%rbp), %rdx     /* j */
    mov -8(%rbp), %r8       /* k */
    
    /* i-1 neighbor */
    test %rsi, %rsi
    jz .skip_im1
    mov %rsi, %r8d
    dec %r8d
    imul %r13, %r8
    imul %r14, %r8
    add %rdx, %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_im1:
    
    /* i+1 neighbor */
    mov %rsi, %r8
    inc %r8
    cmp %r12, %r8
    jge .skip_ip1
    imul %r13, %r8
    imul %r14, %r8
    add %rdx, %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip1:
    
    /* j-1 neighbor */
    test %rdx, %rdx
    jz .skip_jm1
    mov %rsi, %r8
    imul %r13, %r8
    mov %rdx, %r9d
    dec %r9d
    add %r9, %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm1:
    
    /* j+1 neighbor */
    mov %rsi, %r8
    imul %r13, %r8
    mov %rdx, %r9d
    inc %r9d
    cmp %r13, %r9
    jge .skip_jp1
    add %r9, %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp1:
    
    /* k-1 neighbor */
    mov -8(%rbp), %r8
    test %r8, %r8
    jz .skip_km1
    mov %rsi, %r9
    imul %r13, %r9
    add %rdx, %r9
    imul %r14, %r9
    mov %r8, %r8d
    dec %r8d
    add %r8, %r9
    movsd (%r9), %xmm1
    subsd %xmm1, %xmm0
.skip_km1:
    
    /* k+1 neighbor */
    mov -8(%rbp), %r8
    inc %r8
    cmp %r14, %r8
    jge .skip_kp1
    mov %rsi, %r9
    imul %r13, %r9
    add %rdx, %r9
    imul %r14, %r9
    add %r8, %r9
    movsd (%r9), %xmm1
    subsd %xmm1, %xmm0
.skip_kp1:
    
    /* r[idx] -= A*x[idx] */
    mov %rax, %rsi
    movsd (%rbx,%rsi,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%rsi,8)
    
    inc %rax
    jmp .matvec_ax
    
.matvec_done:
    /* p = r */
    xor %rax, %rax
.copy_pr:
    cmp %rax, %r11
    je .copy_pr_done
    movsd (%rbx,%rax,8), %xmm0
    movsd %xmm0, (%r10,%rax,8)
    inc %rax
    jmp .copy_pr
    
.copy_pr_done:
    /* Main CG loop */
    xor %rax, %rax
    
.cg_loop:
    cmp %rax, %r15
    je .cg_exit
    
    /* Compute r^T*r */
    xorpd %xmm0, %xmm0
    xor %rsi, %rsi
.dot_rr:
    cmp %rsi, %r11
    je .dot_rr_done
    movsd (%rbx,%rsi,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .dot_rr
.dot_rr_done:
    movsd %xmm0, -32(%rbp)  /* rTr */
    
    /* Compute p^T*A*p - first compute A*p in ap */
    xor %rsi, %rsi
.matvec_ap:
    cmp %rsi, %r11
    je .matvec_ap_done
    
    /* Similar to A*x computation but using p instead */
    mov %rsi, %rdi
    xor %rdx, %rdx
    mov %r14, %r8d
    div %r8d
    mov %rdx, -40(%rbp)     /* k */
    
    mov %rsi, %rdi
    xor %rdx, %rdx
    mov %r14, %r8d
    div %r8d
    mov %rdi, %rsi
    xor %rdx, %rdx
    mov %r13, %r8d
    div %r8d
    mov %rdx, -48(%rbp)     /* j */
    mov -40(%rbp), %rdx
    
    movsd (%r10,%rsi,8), %xmm0
    mulsd .six(%rip), %xmm0
    
    mov %rax, -56(%rbp)     /* i */
    
    /* Subtract neighbors in p - similar logic */
    mov -56(%rbp), %rdi
    test %rdi, %rdi
    jz .skip_ap_im1
    mov %rdi, %r8d
    dec %r8d
    imul %r13, %r8
    imul %r14, %r8
    add -48(%rbp), %r8
    imul %r14, %r8
    add -40(%rbp), %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_im1:
    
    mov -56(%rbp), %rdi
    inc %rdi
    cmp %r12, %rdi
    jge .skip_ap_ip1
    mov %rdi, %r8d
    dec %r8d
    imul %r13, %r8
    imul %r14, %r8
    add -48(%rbp), %r8
    imul %r14, %r8
    add -40(%rbp), %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_ip1:
    
    mov -48(%rbp), %rdi
    test %rdi, %rdi
    jz .skip_ap_jm1
    mov -56(%rbp), %r8
    imul %r13, %r8
    mov %rdi, %r9d
    dec %r9d
    add %r9, %r8
    imul %r14, %r8
    add -40(%rbp), %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_jm1:
    
    mov -48(%rbp), %rdi
    inc %rdi
    cmp %r13, %rdi
    jge .skip_ap_jp1
    mov -56(%rbp), %r8
    imul %r13, %r8
    mov %rdi, %r9d
    dec %r9d
    add %r9, %r8
    imul %r14, %r8
    add -40(%rbp), %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_jp1:
    
    mov -40(%rbp), %rdi
    test %rdi, %rdi
    jz .skip_ap_km1
    mov -56(%rbp), %r8
    imul %r13, %r8
    add -48(%rbp), %r8
    imul %r14, %r8
    mov %rdi, %r9d
    dec %r9d
    add %r9, %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_km1:
    
    mov -40(%rbp), %rdi
    inc %rdi
    cmp %r14, %rdi
    jge .skip_ap_kp1
    mov -56(%rbp), %r8
    imul %r13, %r8
    add -48(%rbp), %r8
    imul %r14, %r8
    add %rdi, %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_kp1:
    
    movsd %xmm0, (%rcx,%rsi,8)
    
    inc %rsi
    jmp .matvec_ap
    
.matvec_ap_done:
    /* Compute p^T*A*p */
    xorpd %xmm0, %xmm0
    xor %rsi, %rsi
.dot_pap:
    cmp %rsi, %r11
    je .dot_pap_done
    movsd (%r10,%rsi,8), %xmm1
    mulsd (%rcx,%rsi,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .dot_pap
.dot_pap_done:
    movsd %xmm0, -64(%rbp)  /* pTap */
    
    /* alpha = rTr / pTap */
    movsd -32(%rbp), %xmm0
    divsd -64(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)  /* alpha */
    
    /* x += alpha*p, r -= alpha*A*p */
    xor %rsi, %rsi
.update_xr:
    cmp %rsi, %r11
    je .update_xr_done
    
    movsd (%r9,%rsi,8), %xmm0
    movsd -72(%rbp), %xmm1
    movsd (%r10,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9,%rsi,8)
    
    movsd (%rbx,%rsi,8), %xmm0
    movsd -72(%rbp), %xmm1
    movsd (%rcx,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%rbx,%rsi,8)
    
    inc %rsi
    jmp .update_xr
    
.update_xr_done:
    /* Compute new r^T*r */
    xorpd %xmm0, %xmm0
    xor %rsi, %rsi
.dot_new_rr:
    cmp %rsi, %r11
    je .dot_new_rr_done
    movsd (%rbx,%rsi,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .dot_new_rr
.dot_new_rr_done:
    movsd %xmm0, -80(%rbp)  /* new rTr */
    
    /* beta = new_rTr / old_rTr */
    movsd -80(%rbp), %xmm0
    divsd -32(%rbp), %xmm0
    movsd %xmm0, -32(%rbp)  /* reuse for beta */
    
    /* p = r + beta*p */
    xor %rsi, %rsi
.update_p:
    cmp %rsi, %r11
    je .update_p_done
    
    movsd (%rbx,%rsi,8), %xmm0
    movsd -32(%rbp), %xmm1
    movsd (%r10,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r10,%rsi,8)
    
    inc %rsi
    jmp .update_p
    
.update_p_done:
    inc %rax
    jmp .cg_loop
    
.cg_exit:
    /* Return r^T*r */
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.final_dot:
    cmp %rax, %r11
    je .final_dot_done
    movsd (%rbx,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .final_dot
    
.final_dot_done:
    jmp .done
    
.return_zero:
    xorpd %xmm0, %xmm0
    
.done:
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.align 8
.six:
    .double 6.0
