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
    sub $64, %rsp
    
    /* Arguments (System V x86-64 calling convention):
       rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, work at 16(%rbp) */
    
    mov 16(%rbp), %r10      /* work pointer */
    
    /* Compute n = nx*ny*nz */
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    
    mov %rax, %r11          /* r11 = n */
    mov %rdi, %r12          /* r12 = nx */
    mov %rsi, %r13          /* r13 = ny */
    mov %rdx, %r14          /* r14 = nz */
    mov %rcx, %r15          /* r15 = iters */
    
    test %r15, %r15
    jz .return_zero
    
    /* r = work, p = work+n*8, ap = work+2*n*8 */
    mov %r10, %rbx          /* rbx = r */
    lea (%r10,%r11,8), %r10 /* r10 = p (work + n*8) */
    lea (%r10,%r11,8), %rcx /* rcx = ap (work + 2*n*8) */
    
    /* Initialize r = b */
    xor %rax, %rax
.init_loop:
    cmp %rax, %r11
    je .init_done
    movsd (%r8,%rax,8), %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    inc %rax
    jmp .init_loop
    
.init_done:
    /* Compute A*x and subtract from r: r = b - A*x */
    xor %rsi, %rsi          /* rsi = linear index */
    
.matvec_init:
    cmp %rsi, %r11
    je .matvec_init_done
    
    /* Convert linear index rsi to (i,j,k) */
    mov %rsi, %rax
    xor %rdx, %rdx
    mov %r14, %rcx
    div %rcx                /* rax = rsi / nz, rdx = rsi % nz (k) */
    mov %rdx, -8(%rbp)      /* save k */
    
    mov %rax, %rcx
    xor %rdx, %rdx
    mov %r13, %rax
    mov %rcx, %rax          /* rax = quotient (i*ny + j) */
    xor %rdx, %rdx
    div %r13                /* rax = i, rdx = j */
    mov %rax, -16(%rbp)     /* save i */
    mov %rdx, -24(%rbp)     /* save j */
    
    /* Compute (A*x)[idx] = 6*x[idx] - sum of neighbors */
    movsd (%r9,%rsi,8), %xmm0
    mulsd .six(%rip), %xmm0
    
    mov -16(%rbp), %rax     /* i */
    mov -24(%rbp), %rdx     /* j */
    mov -8(%rbp), %rcx      /* k */
    
    /* Check i-1 neighbor */
    test %rax, %rax
    jz .skip_init_im1
    mov %rax, %r8
    dec %r8
    imul %r13, %r8
    add %rdx, %r8
    imul %r14, %r8
    add %rcx, %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_init_im1:
    
    /* Check i+1 neighbor */
    mov -16(%rbp), %rax
    lea 1(%rax), %r8
    cmp %r12, %r8
    jge .skip_init_ip1
    imul %r13, %r8
    add -24(%rbp), %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_init_ip1:
    
    /* Check j-1 neighbor */
    mov -24(%rbp), %rdx
    test %rdx, %rdx
    jz .skip_init_jm1
    mov -16(%rbp), %r8
    imul %r13, %r8
    lea -1(%rdx), %rax
    add %rax, %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_init_jm1:
    
    /* Check j+1 neighbor */
    mov -24(%rbp), %rdx
    lea 1(%rdx), %rax
    cmp %r13, %rax
    jge .skip_init_jp1
    mov -16(%rbp), %r8
    imul %r13, %r8
    add %rax, %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_init_jp1:
    
    /* Check k-1 neighbor */
    mov -8(%rbp), %rcx
    test %rcx, %rcx
    jz .skip_init_km1
    mov -16(%rbp), %r8
    imul %r13, %r8
    add -24(%rbp), %r8
    imul %r14, %r8
    lea -1(%rcx), %rax
    add %rax, %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_init_km1:
    
    /* Check k+1 neighbor */
    mov -8(%rbp), %rcx
    lea 1(%rcx), %rax
    cmp %r14, %rax
    jge .skip_init_kp1
    mov -16(%rbp), %r8
    imul %r13, %r8
    add -24(%rbp), %r8
    imul %r14, %r8
    add %rax, %r8
    movsd (%r9,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_init_kp1:
    
    /* r[idx] = b[idx] - A*x[idx] */
    movsd (%rbx,%rsi,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%rsi,8)
    
    inc %rsi
    jmp .matvec_init
    
.matvec_init_done:
    /* p = r (copy r to p) */
    xor %rax, %rax
.copy_rp:
    cmp %rax, %r11
    je .copy_rp_done
    movsd (%rbx,%rax,8), %xmm0
    movsd %xmm0, (%r10,%rax,8)
    inc %rax
    jmp .copy_rp
    
.copy_rp_done:
    /* Main CG loop: iterate iters times */
    xor %rax, %rax          /* rax = iteration counter */
    
.cg_loop:
    cmp %rax, %r15
    je .cg_exit
    
    /* Compute rTr = r^T * r */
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
    movsd %xmm0, -32(%rbp)  /* save rTr */
    
    /* Compute A*p in ap array */
    xor %rsi, %rsi
.matvec_ap:
    cmp %rsi, %r11
    je .matvec_ap_done
    
    /* Convert linear index rsi to (i,j,k) */
    mov %rsi, %rax
    xor %rdx, %rdx
    mov %r14, %rcx
    div %rcx
    mov %rdx, -8(%rbp)      /* k */
    
    mov %rax, %rcx
    xor %rdx, %rdx
    mov %rax, %rax
    div %r13
    mov %rax, -16(%rbp)     /* i */
    mov %rdx, -24(%rbp)     /* j */
    
    /* Compute (A*p)[idx] = 6*p[idx] - sum of neighbors in p */
    movsd (%r10,%rsi,8), %xmm0
    mulsd .six(%rip), %xmm0
    
    mov -16(%rbp), %rax
    mov -24(%rbp), %rdx
    mov -8(%rbp), %rcx
    
    /* i-1 */
    test %rax, %rax
    jz .skip_ap_im1
    mov %rax, %r8
    dec %r8
    imul %r13, %r8
    add %rdx, %r8
    imul %r14, %r8
    add %rcx, %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_im1:
    
    /* i+1 */
    mov -16(%rbp), %rax
    lea 1(%rax), %r8
    cmp %r12, %r8
    jge .skip_ap_ip1
    imul %r13, %r8
    add -24(%rbp), %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_ip1:
    
    /* j-1 */
    mov -24(%rbp), %rdx
    test %rdx, %rdx
    jz .skip_ap_jm1
    mov -16(%rbp), %r8
    imul %r13, %r8
    lea -1(%rdx), %rax
    add %rax, %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_jm1:
    
    /* j+1 */
    mov -24(%rbp), %rdx
    lea 1(%rdx), %rax
    cmp %r13, %rax
    jge .skip_ap_jp1
    mov -16(%rbp), %r8
    imul %r13, %r8
    add %rax, %r8
    imul %r14, %r8
    add -8(%rbp), %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_jp1:
    
    /* k-1 */
    mov -8(%rbp), %rcx
    test %rcx, %rcx
    jz .skip_ap_km1
    mov -16(%rbp), %r8
    imul %r13, %r8
    add -24(%rbp), %r8
    imul %r14, %r8
    lea -1(%rcx), %rax
    add %rax, %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_km1:
    
    /* k+1 */
    mov -8(%rbp), %rcx
    lea 1(%rcx), %rax
    cmp %r14, %rax
    jge .skip_ap_kp1
    mov -16(%rbp), %r8
    imul %r13, %r8
    add -24(%rbp), %r8
    imul %r14, %r8
    add %rax, %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ap_kp1:
    
    movsd %xmm0, (%rcx,%rsi,8)
    
    inc %rsi
    jmp .matvec_ap
    
.matvec_ap_done:
    /* Compute pTAp = p^T * A*p */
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
    movsd %xmm0, -40(%rbp)  /* save pTAp */
    
    /* alpha = rTr / pTAp */
    movsd -32(%rbp), %xmm0
    divsd -40(%rbp), %xmm0
    movsd %xmm0, -48(%rbp)  /* save alpha */
    
    /* Update x and r: x += alpha*p, r -= alpha*A*p */
    xor %rsi, %rsi
.update_xr:
    cmp %rsi, %r11
    je .update_xr_done
    
    movsd (%r9,%rsi,8), %xmm0
    movsd -48(%rbp), %xmm1
    movsd (%r10,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9,%rsi,8)
    
    movsd (%rbx,%rsi,8), %xmm0
    movsd -48(%rbp), %xmm1
    movsd (%rcx,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%rbx,%rsi,8)
    
    inc %rsi
    jmp .update_xr
    
.update_xr_done:
    /* Compute new rTr */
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
    movsd %xmm0, -56(%rbp)  /* save new rTr */
    
    /* beta = new_rTr / old_rTr */
    movsd -56(%rbp), %xmm0
    divsd -32(%rbp), %xmm0
    movsd %xmm0, -40(%rbp)  /* save beta */
    
    /* Update p: p = r + beta*p */
    xor %rsi, %rsi
.update_p:
    cmp %rsi, %r11
    je .update_p_done
    
    movsd (%rbx,%rsi,8), %xmm0
    movsd -40(%rbp), %xmm1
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
    /* Return rTr */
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
    add $64, %rsp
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
