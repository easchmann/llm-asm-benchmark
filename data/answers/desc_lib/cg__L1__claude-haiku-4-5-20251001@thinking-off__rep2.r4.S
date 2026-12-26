.section .text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Allocate space for locals: rr (-8), alpha (-16), p_ptr (-24), q_ptr (-32) */
    sub $32, %rsp
    
    /* Arguments (System V AMD64 ABI):
     * rdi = nx, rsi = ny, rdx = nz, rcx = iters
     * r8 = b, r9 = x
     * 16(%rbp) = work pointer (7th argument, passed on stack)
     */
    
    mov 16(%rbp), %r10      /* r10 = work */
    
    /* Calculate grid size: nx * ny * nz */
    mov %rdi, %rax
    imul %rsi, %rax         /* rax = nx * ny */
    imul %rdx, %rax         /* rax = nx * ny * nz */
    mov %rax, %r11          /* r11 = total_elements */
    
    /* Save parameters */
    mov %rdi, %r12          /* r12 = nx */
    mov %rsi, %r13          /* r13 = ny */
    mov %rdx, %r14          /* r14 = nz */
    mov %rcx, %r15          /* r15 = iters */
    
    /* work layout: r at offset 0, p at offset size*8, q at offset 2*size*8 */
    mov %r10, %rbx          /* rbx = work base (r) */
    lea (%r10,%r11,8), %rax
    mov %rax, -24(%rbp)     /* save p_ptr at -24(%rbp) */
    lea (%rax,%r11,8), %rax
    mov %rax, -32(%rbp)     /* save q_ptr at -32(%rbp) */
    
    /* Compute q = A(x) into q */
    mov %r9, %rdi           /* input: x */
    mov -32(%rbp), %rsi     /* output: q */
    call apply_A
    
    /* r = b - q (into work + 0) */
    xor %rcx, %rcx
.init_r_loop:
    cmp %r11, %rcx
    jge .init_r_done
    
    movsd (%r8,%rcx,8), %xmm0      /* b[i] */
    mov -32(%rbp), %rax             /* q_ptr */
    movsd (%rax,%rcx,8), %xmm1      /* q[i] */
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rcx,8)     /* r[i] = b[i] - q[i] */
    
    inc %rcx
    jmp .init_r_loop
    
.init_r_done:
    /* p = r (copy r to p) */
    xor %rcx, %rcx
    mov -24(%rbp), %rax     /* p_ptr */
.init_p_loop:
    cmp %r11, %rcx
    jge .init_p_done
    
    movsd (%rbx,%rcx,8), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    
    inc %rcx
    jmp .init_p_loop
    
.init_p_done:
    /* Compute rr = r . r */
    xor %rcx, %rcx
    pxor %xmm0, %xmm0
.rr_init_loop:
    cmp %r11, %rcx
    jge .rr_init_done
    
    movsd (%rbx,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .rr_init_loop
    
.rr_init_done:
    movsd %xmm0, -8(%rbp)   /* store rr at -8(%rbp) */
    
    /* Main iteration loop */
    xor %rcx, %rcx          /* iteration counter */
    
.iter_loop:
    cmp %r15, %rcx
    jge .iter_done
    
    /* Save iteration counter */
    push %rcx
    
    /* Compute q = A(p) */
    mov -24(%rbp), %rdi     /* input: p */
    mov -32(%rbp), %rsi     /* output: q */
    call apply_A
    
    /* Compute alpha = rr / (p . q) */
    movsd -8(%rbp), %xmm0   /* rr */
    xor %rcx, %rcx
    pxor %xmm1, %xmm1       /* p.q = 0 */
    mov -24(%rbp), %rax     /* p_ptr */
    mov -32(%rbp), %rdx     /* q_ptr */
    
.pq_loop:
    cmp %r11, %rcx
    jge .pq_done
    
    movsd (%rax,%rcx,8), %xmm2      /* p[i] */
    movsd (%rdx,%rcx,8), %xmm3      /* q[i] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rcx
    jmp .pq_loop
    
.pq_done:
    divsd %xmm1, %xmm0     /* alpha = rr / (p.q) */
    movsd %xmm0, -16(%rbp)  /* store alpha at -16(%rbp) */
    
    /* x = x + alpha*p */
    xor %rcx, %rcx
    mov -24(%rbp), %rax     /* p_ptr */
.x_update_loop:
    cmp %r11, %rcx
    jge .x_update_done
    
    movsd (%r9,%rcx,8), %xmm1
    movsd (%rax,%rcx,8), %xmm2
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9,%rcx,8)
    
    inc %rcx
    jmp .x_update_loop
    
.x_update_done:
    /* r = r - alpha*q */
    xor %rcx, %rcx
    mov -32(%rbp), %rax     /* q_ptr */
.r_update_loop:
    cmp %r11, %rcx
    jge .r_update_done
    
    movsd (%rbx,%rcx,8), %xmm1
    movsd (%rax,%rcx,8), %xmm2
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, (%rbx,%rcx,8)
    
    inc %rcx
    jmp .r_update_loop
    
.r_update_done:
    /* Compute rr_new = r . r */
    xor %rcx, %rcx
    pxor %xmm1, %xmm1
.rr_new_loop:
    cmp %r11, %rcx
    jge .rr_new_done
    
    movsd (%rbx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rcx
    jmp .rr_new_loop
    
.rr_new_done:
    /* beta = rr_new / rr */
    movsd -8(%rbp), %xmm2
    divsd %xmm2, %xmm1
    
    /* p = r + beta*p */
    xor %rcx, %rcx
    mov -24(%rbp), %rax     /* p_ptr */
.p_update_loop:
    cmp %r11, %rcx
    jge .p_update_done
    
    movsd (%rax,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%rbx,%rcx,8), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    
    inc %rcx
    jmp .p_update_loop
    
.p_update_done:
    /* rr = rr_new */
    xor %rcx, %rcx
    pxor %xmm0, %xmm0
.rr_update_loop:
    cmp %r11, %rcx
    jge .rr_update_done
    
    movsd (%rbx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rcx
    jmp .rr_update_loop
    
.rr_update_done:
    movsd %xmm0, -8(%rbp)
    
    pop %rcx
    inc %rcx
    jmp .iter_loop
    
.iter_done:
    movsd -8(%rbp), %xmm0
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

apply_A:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $8, %rsp
    
    /* rdi = input, rsi = output */
    /* r11 = total elements, r12 = nx, r13 = ny, r14 = nz, r15 = iters (preserved from caller) */
    
    xor %r10, %r10          /* index counter */
    
    /* Precompute ny*nz */
    mov %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)      /* ny_nz at -8(%rbp) */
    
.apply_a_loop:
    cmp %r11, %r10
    jge .apply_a_done
    
    /* Decompose linear index to (i, j, k) */
    mov %r10, %rax
    mov -8(%rbp), %rcx      /* rcx = ny*nz */
    
    xor %rdx, %rdx
    div %rcx                /* rax = i, rdx = j*nz + k */
    mov %rax, %r8           /* r8 = i */
    
    mov %rdx, %rax          /* rax = j*nz + k */
    xor %rdx, %rdx
    div %r14                /* rax = j, rdx = k */
    mov %rax, %r9           /* r9 = j */
    mov %rdx, %rbx          /* rbx = k */
    
    /* Compute 6*u[i,j,k] */
    movsd (%rdi,%r10,8), %xmm0
    mulsd .six(%rip), %xmm0
    
    /* Subtract u[i-1,j,k] if i > 0 */
    cmp $0, %r8
    je .skip_iminus
    mov %r8, %rax
    dec %rax
    mov -8(%rbp), %rcx
    imul %rcx, %rax
    add %r9, %rax
    imul %r14, %rax
    add %rbx, %rax
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_iminus:
    
    /* Subtract u[i+1,j,k] if i < nx-1 */
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jge .skip_iplus
    dec %rax
    inc %rax
    mov -8(%rbp), %rcx
    imul %rcx, %rax
    add %r9, %rax
    imul %r14, %rax
    add %rbx, %rax
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_iplus:
    
    /* Subtract u[i,j-1,k] if j > 0 */
    cmp $0, %r9
    je .skip_jminus
    mov %r8, %rax
    mov -8(%rbp), %rcx
    imul %rcx, %rax
    mov %r9, %rcx
    dec %rcx
    imul %r14, %rcx
    add %rcx, %rax
    add %rbx, %rax
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jminus:
    
    /* Subtract u[i,j+1,k] if j < ny-1 */
    mov %r9, %rax
    inc %rax
    cmp %r13, %rax
    jge .skip_jplus
    mov %r8, %rcx
    mov -8(%rbp), %rdx
    imul %rdx, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %rbx, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jplus:
    
    /* Subtract u[i,j,k-1] if k > 0 */
    cmp $0, %rbx
    je .skip_kminus
    mov %r8, %rax
    mov -8(%rbp), %rcx
    imul %rcx, %rax
    add %r9, %rax
    imul %r14, %rax
    mov %rbx, %rcx
    dec %rcx
    add %rcx, %rax
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kminus:
    
    /* Subtract u[i,j,k+1] if k < nz-1 */
    mov %rbx, %rax
    inc %rax
    cmp %r14, %rax
    jge .skip_kplus
    mov %r8, %rcx
    mov -8(%rbp), %rdx
    imul %rdx, %rcx
    add %r9, %rcx
    imul %r14, %rcx
    add %rax, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kplus:
    
    /* Store result */
    movsd %xmm0, (%rsi,%r10,8)
    
    inc %r10
    jmp .apply_a_loop
    
.apply_a_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.six:
    .double 6.0
