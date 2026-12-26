.text
.globl cg

/*
 * double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 * rdi = nx
 * rsi = ny
 * rdx = nz
 * rcx = iters
 * r8  = b
 * r9  = x
 * rsp+8 = work (stack argument)
 */

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $88, %rsp              /* Allocate local variables, align to 16 */
    
    mov %rdi, %r12             /* r12 = nx */
    mov %rsi, %r13             /* r13 = ny */
    mov %rdx, %r14             /* r14 = nz */
    mov %rcx, %r15             /* r15 = iters */
    mov %r8, %rbx              /* rbx = b */
    mov %r9, %r10              /* r10 = x */
    mov 16(%rbp), %r11         /* r11 = work */
    
    /* Calculate grid size: nx * ny * nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)         /* grid_size */
    
    /* work layout: r = work, p = work + grid_size*8, Ap = work + 2*grid_size*8 */
    mov %r11, -16(%rbp)        /* r_addr */
    mov %rax, %rcx
    shl $3, %rcx               /* rcx = grid_size * 8 bytes */
    add %r11, %rcx
    mov %rcx, -24(%rbp)        /* p_addr */
    mov %rax, %rcx
    shl $4, %rcx               /* rcx = grid_size * 16 bytes */
    add %r11, %rcx
    mov %rcx, -32(%rbp)        /* Ap_addr */
    
    /* Initialize: r = b - A*x */
    /* First compute A*x and store in Ap */
    mov %r10, -40(%rbp)        /* source_addr = x */
    call .compute_Ax
    
    /* r = b - A*x (Ap contains A*x) */
    mov -8(%rbp), %rcx         /* grid_size */
    xor %rax, %rax             /* i = 0 */
    mov %rbx, %rsi             /* b */
    mov -32(%rbp), %rdi        /* Ap (contains A*x) */
    mov -16(%rbp), %r8         /* r */
    
.init_r_loop:
    cmp %rcx, %rax
    jge .init_r_done
    vmovsd (%rsi,%rax,8), %xmm0
    vmovsd (%rdi,%rax,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rax,8)
    inc %rax
    jmp .init_r_loop
    
.init_r_done:
    /* p = r */
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rsi        /* r */
    mov -24(%rbp), %rdi        /* p */
    xor %rax, %rax
    
.init_p_loop:
    cmp %rcx, %rax
    jge .init_p_done
    vmovsd (%rsi,%rax,8), %xmm0
    vmovsd %xmm0, (%rdi,%rax,8)
    inc %rax
    jmp .init_p_loop
    
.init_p_done:
    /* CG iteration loop */
    xor %r8d, %r8d             /* iteration counter */
    vxorpd %xmm0, %xmm0, %xmm0
    
.cg_loop:
    cmp %r15, %r8
    jge .cg_done
    
    /* Compute r.r */
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rsi        /* r */
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rax, %rax
    
.rr_loop:
    cmp %rcx, %rax
    jge .rr_done
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .rr_loop
    
.rr_done:
    vmovsd %xmm0, -48(%rbp)    /* rr_old */
    
    /* Compute A*p */
    mov -24(%rbp), %rax
    mov %rax, -40(%rbp)        /* source_addr = p */
    call .compute_Ax
    
    /* Compute p.(A*p) */
    mov -8(%rbp), %rcx
    mov -24(%rbp), %rsi        /* p */
    mov -32(%rbp), %rdi        /* Ap */
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rax, %rax
    
.pap_loop:
    cmp %rcx, %rax
    jge .pap_done
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdi,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rax
    jmp .pap_loop
    
.pap_done:
    vmovsd %xmm0, -56(%rbp)    /* pap */
    
    /* alpha = r.r / p.(A*p) */
    vmovsd -48(%rbp), %xmm0
    vmovsd -56(%rbp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -64(%rbp)    /* alpha */
    
    /* x += alpha * p */
    mov -8(%rbp), %rcx
    mov %r10, %rsi             /* x */
    mov -24(%rbp), %rdi        /* p */
    vmovsd -64(%rbp), %xmm2
    xor %rax, %rax
    
.x_update_loop:
    cmp %rcx, %rax
    jge .x_update_done
    vmovsd (%rsi,%rax,8), %xmm0
    vmovsd (%rdi,%rax,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%rax,8)
    inc %rax
    jmp .x_update_loop
    
.x_update_done:
    /* r -= alpha * A*p */
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rsi        /* r */
    mov -32(%rbp), %rdi        /* Ap */
    vmovsd -64(%rbp), %xmm2
    xor %rax, %rax
    
.r_update_loop:
    cmp %rcx, %rax
    jge .r_update_done
    vmovsd (%rsi,%rax,8), %xmm0
    vmovsd (%rdi,%rax,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%rax,8)
    inc %rax
    jmp .r_update_loop
    
.r_update_done:
    /* Compute new r.r */
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rsi        /* r */
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rax, %rax
    
.rr_new_loop:
    cmp %rcx, %rax
    jge .rr_new_done
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .rr_new_loop
    
.rr_new_done:
    vmovsd %xmm0, -72(%rbp)    /* rr_new */
    
    /* beta = rr_new / rr_old */
    vmovsd -72(%rbp), %xmm0
    vmovsd -48(%rbp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -80(%rbp)    /* beta */
    
    /* p = r + beta * p */
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rsi        /* r */
    mov -24(%rbp), %rdi        /* p */
    vmovsd -80(%rbp), %xmm2
    xor %rax, %rax
    
.p_update_loop:
    cmp %rcx, %rax
    jge .p_update_done
    vmovsd (%rdi,%rax,8), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd (%rsi,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rax,8)
    inc %rax
    jmp .p_update_loop
    
.p_update_done:
    inc %r8
    jmp .cg_loop
    
.cg_done:
    vmovsd -72(%rbp), %xmm0
    jmp .return
    
.return:
    add $88, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Compute A*u and store result in Ap
   -40(%rbp) contains pointer to source vector (x or p)
   result stored in Ap at -32(%rbp)
   Uses r12=nx, r13=ny, r14=nz from caller
*/
.compute_Ax:
    push %rbx
    push %r8
    push %r9
    
    mov -40(%rbp), %rsi        /* source array */
    mov -32(%rbp), %rdi        /* result array (Ap) */
    
    xor %rax, %rax             /* i = 0 */
    
.Ax_i_loop:
    cmp %r12, %rax
    jge .Ax_done
    xor %rbx, %rbx             /* j = 0 */
    
.Ax_j_loop:
    cmp %r13, %rbx
    jge .Ax_i_next
    xor %r9, %r9               /* k = 0 */
    
.Ax_k_loop:
    cmp %r14, %r9
    jge .Ax_j_next
    
    /* Compute index: (i*ny + j)*nz + k */
    mov %rax, %r8
    imul %r13, %r8
    add %rbx, %r8
    imul %r14, %r8
    add %r9, %r8
    
    /* Load center value and multiply by 6 */
    vmovsd (%rsi,%r8,8), %xmm0
    vmulsd .coeff6(%rip), %xmm0, %xmm0
    
    /* Subtract i-1 neighbor */
    cmp $0, %rax
    je .skip_im1
    mov %rax, %r10
    dec %r10
    imul %r13, %r10
    add %rbx, %r10
    imul %r14, %r10
    add %r9, %r10
    vmovsd (%rsi,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    
.skip_im1:
    /* Subtract i+1 neighbor */
    mov %rax, %r10
    inc %r10
    cmp %r12, %r10
    jge .skip_ip1
    dec %r10
    imul %r13, %r10
    add %rbx, %r10
    imul %r14, %r10
    add %r9, %r10
    inc %r10
    vmovsd (%rsi,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    
.skip_ip1:
    /* Subtract j-1 neighbor */
    cmp $0, %rbx
    je .skip_jm1
    mov %rax, %r10
    imul %r13, %r10
    add %rbx, %r10
    dec %r10
    imul %r14, %r10
    add %r9, %r10
    vmovsd (%rsi,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    
.skip_jm1:
    /* Subtract j+1 neighbor */
    mov %rax, %r10
    imul %r13, %r10
    add %rbx, %r10
    inc %r10
    cmp %r13, %r10
    jge .skip_jp1
    dec %r10
    imul %r14, %r10
    add %r9, %r10
    inc %r10
    vmovsd (%rsi,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    
.skip_jp1:
    /* Subtract k-1 neighbor */
    cmp $0, %r9
    je .skip_km1
    mov %rax, %r10
    imul %r13, %r10
    add %rbx, %r10
    imul %r14, %r10
    add %r9, %r10
    dec %r10
    vmovsd (%rsi,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    
.skip_km1:
    /* Subtract k+1 neighbor */
    mov %r9, %r10
    inc %r10
    cmp %r14, %r10
    jge .skip_kp1
    mov %rax, %r10
    imul %r13, %r10
    add %rbx, %r10
    imul %r14, %r10
    add %r9, %r10
    inc %r10
    vmovsd (%rsi,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    
.skip_kp1:
    /* Store result */
    mov %rax, %r10
    imul %r13, %r10
    add %rbx, %r10
    imul %r14, %r10
    add %r9, %r10
    vmovsd %xmm0, (%rdi,%r10,8)
    
    inc %r9
    jmp .Ax_k_loop
    
.Ax_j_next:
    inc %rbx
    jmp .Ax_j_loop
    
.Ax_i_next:
    inc %rax
    jmp .Ax_i_loop
    
.Ax_done:
    pop %r9
    pop %r8
    pop %rbx
    ret

.data
.coeff6:
    .double 6.0
