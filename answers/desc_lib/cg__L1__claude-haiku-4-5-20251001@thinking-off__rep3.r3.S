/* x86-64 assembly implementation of conjugate gradient method
 * double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 */

.globl cg
.text

cg:
    /* rdi = nx, rsi = ny, rdx = nz, rcx = iters
       r8 = b, r9 = x, stack+8 = work */
    
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp             /* Align stack to 16 bytes */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save parameters */
    mov %rdi, %r12           /* r12 = nx */
    mov %rsi, %r13           /* r13 = ny */
    mov %rdx, %r14           /* r14 = nz */
    mov %rcx, %r15           /* r15 = iters */
    mov %r8, %rbx            /* rbx = b */
    mov %r9, %r10            /* r10 = x */
    
    /* Calculate total grid size: nx*ny*nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    /* rax = total size = nx*ny*nz */
    
    mov 48(%rbp), %r8        /* r8 = work pointer */
    
    /* Use work array layout:
       work[0:n) = r
       work[n:2n) = p
       work[2n:3n) = q */
    
    mov %r8, %r9             /* r9 = r pointer */
    lea (%r8,%rax,8), %r11   /* r11 = p pointer = work + n*8 */
    lea (%r8,%rax,8), %rcx   /* rcx = temp for q pointer calculation */
    add %rax, %rcx
    shl $3, %rax             /* rax = rax * 8 for q offset */
    lea (%r8,%rax), %rcx     /* rcx = q pointer = work + 2n*8 */
    
    /* First compute A(x) and store in q */
    push %rax                /* Save size*8 on stack */
    push %rcx                /* Save q pointer */
    push %r11                /* Save p pointer */
    push %r9                 /* Save r pointer */
    
    /* Restore size for later use */
    mov 48(%rbp), %r8        /* r8 = work pointer */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    
    mov %r10, %rsi           /* rsi = x input */
    mov %rcx, %rdi           /* rdi = q output */
    call apply_a_internal
    
    pop %r9                  /* Restore r pointer */
    pop %r11                 /* Restore p pointer */
    pop %rcx                 /* Restore q pointer */
    pop %rdx                 /* Restore size*8 on stack */
    
    /* r = b - A(x): r[i] = b[i] - q[i] */
    xor %rdx, %rdx           /* rdx = loop counter */
.L_init_r:
    cmp %rax, %rdx
    jge .L_init_r_done
    movsd (%rbx,%rdx,8), %xmm0
    subsd (%rcx,%rdx,8), %xmm0
    movsd %xmm0, (%r9,%rdx,8)
    inc %rdx
    jmp .L_init_r
    
.L_init_r_done:
    /* p = r */
    xor %rdx, %rdx
.L_init_p:
    cmp %rax, %rdx
    jge .L_init_p_done
    movsd (%r9,%rdx,8), %xmm0
    movsd %xmm0, (%r11,%rdx,8)
    inc %rdx
    jmp .L_init_p
    
.L_init_p_done:
    /* Compute rr = r.r */
    pxor %xmm0, %xmm0       /* rr accumulator */
    xor %rdx, %rdx
.L_compute_rr:
    cmp %rax, %rdx
    jge .L_compute_rr_done
    movsd (%r9,%rdx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .L_compute_rr
    
.L_compute_rr_done:
    movapd %xmm0, %xmm15    /* xmm15 = rr (current) */
    
    /* Main iteration loop */
    xor %rdx, %rdx          /* rdx = iteration counter */
.L_iter_loop:
    cmp %r15, %rdx
    jge .L_iter_done
    
    /* q = A(p) */
    push %rax
    push %rcx
    push %r11
    push %r9
    
    mov %r11, %rsi          /* rsi = p input */
    mov %rcx, %rdi          /* rdi = q output */
    call apply_a_internal
    
    pop %r9
    pop %r11
    pop %rcx
    pop %rax
    
    /* Compute p.q */
    pxor %xmm1, %xmm1
    xor %rbx, %rbx
.L_compute_pq:
    cmp %rax, %rbx
    jge .L_compute_pq_done
    movsd (%r11,%rbx,8), %xmm2
    movsd (%rcx,%rbx,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rbx
    jmp .L_compute_pq
    
.L_compute_pq_done:
    /* alpha = rr / (p.q) */
    movsd %xmm15, %xmm0
    divsd %xmm1, %xmm0     /* xmm0 = alpha */
    
    /* x = x + alpha*p */
    xor %rbx, %rbx
.L_update_x:
    cmp %rax, %rbx
    jge .L_update_x_done
    movsd (%r10,%rbx,8), %xmm2
    movsd (%r11,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%rbx,8)
    inc %rbx
    jmp .L_update_x
    
.L_update_x_done:
    /* r = r - alpha*q */
    xor %rbx, %rbx
.L_update_r:
    cmp %rax, %rbx
    jge .L_update_r_done
    movsd (%r9,%rbx,8), %xmm2
    movsd (%rcx,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%rbx,8)
    inc %rbx
    jmp .L_update_r
    
.L_update_r_done:
    /* Compute rr_new = r.r */
    pxor %xmm1, %xmm1
    xor %rbx, %rbx
.L_compute_rr_new:
    cmp %rax, %rbx
    jge .L_compute_rr_new_done
    movsd (%r9,%rbx,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    inc %rbx
    jmp .L_compute_rr_new
    
.L_compute_rr_new_done:
    /* beta = rr_new / rr */
    movsd %xmm1, %xmm2
    divsd %xmm15, %xmm2    /* xmm2 = beta */
    
    /* p = r + beta*p */
    xor %rbx, %rbx
.L_update_p:
    cmp %rax, %rbx
    jge .L_update_p_done
    movsd (%r9,%rbx,8), %xmm3
    movsd (%r11,%rbx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r11,%rbx,8)
    inc %rbx
    jmp .L_update_p
    
.L_update_p_done:
    /* rr = rr_new */
    movapd %xmm1, %xmm15
    
    inc %rdx
    jmp .L_iter_loop
    
.L_iter_done:
    movsd %xmm15, %xmm0    /* return rr */
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $8, %rsp
    pop %rbp
    ret

/* Helper function: apply_a_internal
 * Input: rsi = input vector (x or p)
 *        rdi = output vector (q or temp)
 * Uses: r12 = nx, r13 = ny, r14 = nz
 * Other registers set up by caller
 */
apply_a_internal:
    push %rbp
    mov %rsp, %rbp
    
    xor %r8, %r8            /* i = 0 */
.L_a_i_loop:
    cmp %r12, %r8
    jge .L_a_i_done
    
    xor %r9, %r9            /* j = 0 */
.L_a_j_loop:
    cmp %r13, %r9
    jge .L_a_j_done
    
    xor %r10, %r10          /* k = 0 */
.L_a_k_loop:
    cmp %r14, %r10
    jge .L_a_k_done
    
    /* idx = (i*ny + j)*nz + k */
    mov %r8, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r14, %rbx
    add %r10, %rbx
    
    /* Load u[i,j,k] * 6 */
    movsd (%rsi,%rbx,8), %xmm0
    mulsd .L_six(%rip), %xmm0
    
    /* Subtract neighbors */
    /* u[i-1,j,k] */
    cmp $0, %r8
    je .L_skip_im1
    mov %r8, %rax
    dec %rax
    mov %rax, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    subsd (%rsi,%rcx,8), %xmm0
.L_skip_im1:
    
    /* u[i+1,j,k] */
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jge .L_skip_ip1
    mov %rax, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    subsd (%rsi,%rcx,8), %xmm0
.L_skip_ip1:
    
    /* u[i,j-1,k] */
    cmp $0, %r9
    je .L_skip_jm1
    mov %r9, %rax
    dec %rax
    mov %r8, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    subsd (%rsi,%rcx,8), %xmm0
.L_skip_jm1:
    
    /* u[i,j+1,k] */
    mov %r9, %rax
    inc %rax
    cmp %r13, %rax
    jge .L_skip_jp1
    mov %r8, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %r10, %rcx
    subsd (%rsi,%rcx,8), %xmm0
.L_skip_jp1:
    
    /* u[i,j,k-1] */
    cmp $0, %r10
    je .L_skip_km1
    mov %r10, %rax
    dec %rax
    mov %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    imul %r14, %rcx
    add %rax, %rcx
    subsd (%rsi,%rcx,8), %xmm0
.L_skip_km1:
    
    /* u[i,j,k+1] */
    mov %r10, %rax
    inc %rax
    cmp %r14, %rax
    jge .L_skip_kp1
    mov %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    imul %r14, %rcx
    add %rax, %rcx
    subsd (%rsi,%rcx,8), %xmm0
.L_skip_kp1:
    
    movsd %xmm0, (%rdi,%rbx,8)
    
    inc %r10
    jmp .L_a_k_loop
    
.L_a_k_done:
    inc %r9
    jmp .L_a_j_loop
    
.L_a_j_done:
    inc %r8
    jmp .L_a_i_loop
    
.L_a_i_done:
    pop %rbp
    ret

.data
.L_six:
    .double 6.0
