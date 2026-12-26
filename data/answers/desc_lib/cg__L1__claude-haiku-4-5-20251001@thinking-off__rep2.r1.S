.section .text
.globl cg

/* 
 * x86-64 assembly implementation of the conjugate gradient solver
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = nx
 *   rsi = ny
 *   rdx = nz
 *   rcx = iters
 *   r8  = b (const double *)
 *   r9  = x (double *)
 *   rax = work (double *)  [passed on stack at rsp+8]
 */

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    /* Get work pointer from stack */
    mov 48(%rbp), %r10      /* work pointer */
    
    /* Calculate grid size: nx * ny * nz */
    mov %rdi, %rax
    imul %rsi, %rax         /* rax = nx * ny */
    imul %rdx, %rax         /* rax = nx * ny * nz */
    
    /* Save values for later use */
    mov %rax, %r11          /* r11 = total_elements */
    mov %rdi, %r12          /* r12 = nx */
    mov %rsi, %r13          /* r13 = ny */
    mov %rdx, %r14          /* r14 = nz */
    mov %rcx, %r15          /* r15 = iters */
    
    /* work layout: r, p, q at offsets 0, size, 2*size */
    mov %r10, %rbx          /* rbx = work base */
    
    /* Initialize: r = b - A(x) */
    /* First compute A(x) into q (work + 2*size) */
    lea (%r10,%r11,8), %rcx
    lea (%rcx,%r11,8), %rcx /* rcx = work + 2*size (q) */
    
    mov %r9, %rdi           /* rdi = x */
    call apply_A            /* q = A(x) */
    
    /* Now compute r = b - q into r (work + 0) */
    xor %r10, %r10          /* index */
    
.init_r_loop:
    cmp %r11, %r10
    jge .init_r_done
    
    movsd (%r8,%r10,8), %xmm0      /* b[i] */
    movsd (%rcx,%r10,8), %xmm1     /* q[i] = A(x)[i] */
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%r10,8)     /* r[i] = b[i] - A(x)[i] */
    
    inc %r10
    jmp .init_r_loop
    
.init_r_done:
    /* p = r (copy r to p at work + size) */
    xor %r10, %r10
    lea (%rbx,%r11,8), %rax         /* p = work + size */
    
.init_p_loop:
    cmp %r11, %r10
    jge .init_p_done
    
    movsd (%rbx,%r10,8), %xmm0
    movsd %xmm0, (%rax,%r10,8)
    
    inc %r10
    jmp .init_p_loop
    
.init_p_done:
    /* Compute rr = r . r */
    xor %r10, %r10
    pxor %xmm0, %xmm0               /* sum = 0 */
    
.rr_init_loop:
    cmp %r11, %r10
    jge .rr_init_done
    
    movsd (%rbx,%r10,8), %xmm1      /* r[i] */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .rr_init_loop
    
.rr_init_done:
    /* rr is in xmm0, save it */
    movsd %xmm0, -8(%rbp)
    
    /* Main iteration loop */
    xor %r10, %r10          /* iteration counter */
    
.iter_loop:
    cmp %r15, %r10
    jge .iter_done
    
    /* Compute q = A(p) into work + 2*size */
    lea (%rbx,%r11,8), %rdi         /* p = work + size */
    lea (%rbx,%r11,8), %rax
    lea (%rax,%r11,8), %rcx         /* q = work + 2*size */
    call apply_A
    
    /* Compute alpha = rr / (p . q) */
    movsd -8(%rbp), %xmm0           /* rr */
    xor %r10, %r10
    pxor %xmm1, %xmm1               /* p.q = 0 */
    
.pq_loop:
    cmp %r11, %r10
    jge .pq_done
    
    lea (%rbx,%r11,8), %rax         /* p = work + size */
    movsd (%rax,%r10,8), %xmm2      /* p[i] */
    lea (%rbx,%r11,8), %rax
    lea (%rax,%r11,8), %rax         /* q = work + 2*size */
    movsd (%rax,%r10,8), %xmm3      /* q[i] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .pq_loop
    
.pq_done:
    /* alpha = rr / (p.q) in xmm0 / xmm1 */
    divsd %xmm1, %xmm0
    /* alpha now in xmm0, save it */
    movsd %xmm0, -16(%rbp)
    
    /* x = x + alpha*p */
    xor %r10, %r10
.x_update_loop:
    cmp %r11, %r10
    jge .x_update_done
    
    movsd (%r9,%r10,8), %xmm1       /* x[i] */
    lea (%rbx,%r11,8), %rax         /* p = work + size */
    movsd (%rax,%r10,8), %xmm2      /* p[i] */
    movsd -16(%rbp), %xmm0          /* alpha */
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9,%r10,8)
    
    inc %r10
    jmp .x_update_loop
    
.x_update_done:
    /* r = r - alpha*q */
    xor %r10, %r10
.r_update_loop:
    cmp %r11, %r10
    jge .r_update_done
    
    movsd (%rbx,%r10,8), %xmm1      /* r[i] */
    lea (%rbx,%r11,8), %rax
    lea (%rax,%r11,8), %rax         /* q = work + 2*size */
    movsd (%rax,%r10,8), %xmm2      /* q[i] */
    movsd -16(%rbp), %xmm0          /* alpha */
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, (%rbx,%r10,8)
    
    inc %r10
    jmp .r_update_loop
    
.r_update_done:
    /* Compute rr_new = r . r */
    xor %r10, %r10
    pxor %xmm1, %xmm1
.rr_new_loop:
    cmp %r11, %r10
    jge .rr_new_done
    
    movsd (%rbx,%r10,8), %xmm2      /* r[i] */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .rr_new_loop
    
.rr_new_done:
    /* rr_new in xmm1 */
    movsd -8(%rbp), %xmm2           /* old rr */
    
    /* p = r + (rr_new/rr)*p */
    divsd %xmm2, %xmm1             /* beta = rr_new / rr */
    
    xor %r10, %r10
.p_update_loop:
    cmp %r11, %r10
    jge .p_update_done
    
    lea (%rbx,%r11,8), %rax         /* p = work + size */
    movsd (%rax,%r10,8), %xmm0      /* p[i] */
    mulsd %xmm1, %xmm0              /* beta * p[i] */
    movsd (%rbx,%r10,8), %xmm2      /* r[i] */
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax,%r10,8)
    
    inc %r10
    jmp .p_update_loop
    
.p_update_done:
    /* Update rr = rr_new */
    movsd %xmm1, -8(%rbp)
    
    inc %r10
    jmp .iter_loop
    
.iter_done:
    /* Load final rr value */
    movsd -8(%rbp), %xmm0
    
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* 
 * Helper function: apply_A
 * Compute q = A(p) where p is the input vector (in rdi)
 * and q is the output vector (in rcx)
 * Uses: r11=total_elements, r12=nx, r13=ny, r14=nz
 */
apply_A:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    /* rdi = input p, rcx = output q */
    /* r12 = nx, r13 = ny, r14 = nz, r11 = total_elements */
    
    xor %r10, %r10          /* index */
    
.apply_a_loop:
    cmp %r11, %r10
    jge .apply_a_done
    
    /* Decompose index into i, j, k */
    mov %r10, %rax
    xor %rdx, %rdx
    mov %r13, %rbx
    imul %r14, %rbx
    div %rbx                /* rax = i, rdx = j*nz + k */
    mov %rax, %r8           /* r8 = i */
    
    mov %rdx, %rax
    xor %rdx, %rdx
    div %r14                /* rax = j, rdx = k */
    mov %rax, %r9           /* r9 = j */
    mov %rdx, %rax
    mov %rax, %rbx          /* rbx = k */
    
    /* Compute 6*u[i,j,k] */
    movsd (%rdi,%r10,8), %xmm0
    mulsd .six(%rip), %xmm0
    
    /* Subtract neighbors */
    
    /* u[i-1,j,k] */
    cmp $0, %r8
    je .skip_iminus
    mov %r8, %rax
    dec %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %rbx, %rax
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_iminus:
    
    /* u[i+1,j,k] */
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jge .skip_iplus
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %rbx, %rax
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_iplus:
    
    /* u[i,j-1,k] */
    cmp $0, %r9
    je .skip_jminus
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rdx
    dec %rdx
    add %rdx, %rax
    imul %r14, %rax
    add %rbx, %rax
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jminus:
    
    /* u[i,j+1,k] */
    mov %r9, %rax
    inc %rax
    cmp %r13, %rax
    jge .skip_jplus
    mov %r8, %rdx
    imul %r13, %rdx
    add %rax, %rdx
    imul %r14, %rdx
    add %rbx, %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jplus:
    
    /* u[i,j,k-1] */
    cmp $0, %rbx
    je .skip_kminus
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    mov %rbx, %rdx
    dec %rdx
    add %rdx, %rax
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kminus:
    
    /* u[i,j,k+1] */
    mov %rbx, %rax
    inc %rax
    cmp %r14, %rax
    jge .skip_kplus
    mov %r8, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    imul %r14, %rdx
    add %rax, %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kplus:
    
    /* Store result in q */
    movsd %xmm0, (%rcx,%r10,8)
    
    inc %r10
    jmp .apply_a_loop
    
.apply_a_done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.six:
    .double 6.0
