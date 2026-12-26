/* x86-64 assembly implementation of conjugate gradient method
 * double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 * rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x, stack+8 = work
 */

.globl cg
.text

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp              /* Align stack to 16 bytes */
    
    /* Save parameters */
    mov %rdi, %r12            /* r12 = nx */
    mov %rsi, %r13            /* r13 = ny */
    mov %rdx, %r14            /* r14 = nz */
    mov %rcx, %r15            /* r15 = iters */
    mov %r8, %rbx             /* rbx = b */
    mov %r9, %r10             /* r10 = x */
    
    /* Calculate total grid size: nx*ny*nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11            /* r11 = n (total size) */
    
    /* Get work pointer from stack */
    mov 48(%rbp), %r8         /* r8 = work pointer */
    
    /* Work array layout:
       work[0:n) = r
       work[n:2n) = p
       work[2n:3n) = q */
    
    mov %r8, %rcx             /* rcx = r pointer */
    mov %r11, %rax
    shl $3, %rax              /* rax = n*8 */
    lea (%r8,%rax,1), %rdx    /* rdx = p pointer = work + n*8 */
    lea (%r8,%rax,2), %rsi    /* rsi = q pointer = work + 2n*8 */
    
    /* First compute A(x) and store in q */
    /* Call apply_a with rsi = x (input), rdi = q (output) */
    mov %r10, %rsi            /* rsi = x input */
    mov %rsi, %rdi            /* rdi = q output */
    
    call apply_a_internal
    
    /* r = b - A(x): r[i] = b[i] - q[i] */
    xor %rax, %rax
.L_init_r:
    cmp %r11, %rax
    jge .L_init_r_done
    movsd (%rbx,%rax,8), %xmm0
    subsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    inc %rax
    jmp .L_init_r
    
.L_init_r_done:
    /* p = r */
    xor %rax, %rax
.L_init_p:
    cmp %r11, %rax
    jge .L_init_p_done
    movsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    inc %rax
    jmp .L_init_p
    
.L_init_p_done:
    /* Compute rr = r.r */
    pxor %xmm0, %xmm0
    xor %rax, %rax
.L_compute_rr:
    cmp %r11, %rax
    jge .L_compute_rr_done
    movsd (%rcx,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_compute_rr
    
.L_compute_rr_done:
    movapd %xmm0, %xmm15      /* xmm15 = rr (current) */
    
    /* Main iteration loop */
    xor %rax, %rax            /* rax = iteration counter */
.L_iter_loop:
    cmp %r15, %rax
    jge .L_iter_done
    
    /* q = A(p) */
    mov %rdx, %rsi            /* rsi = p input */
    mov %rsi, %rdi            /* rdi = q output */
    call apply_a_internal
    
    /* Compute p.q */
    pxor %xmm1, %xmm1
    xor %r9, %r9
.L_compute_pq:
    cmp %r11, %r9
    jge .L_compute_pq_done
    movsd (%rdx,%r9,8), %xmm2
    movsd (%rsi,%r9,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r9
    jmp .L_compute_pq
    
.L_compute_pq_done:
    /* alpha = rr / (p.q) */
    movsd %xmm15, %xmm0
    divsd %xmm1, %xmm0       /* xmm0 = alpha */
    
    /* x = x + alpha*p */
    xor %r9, %r9
.L_update_x:
    cmp %r11, %r9
    jge .L_update_x_done
    movsd (%r10,%r9,8), %xmm2
    movsd (%rdx,%r9,8), %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%r9,8)
    inc %r9
    jmp .L_update_x
    
.L_update_x_done:
    /* r = r - alpha*q */
    xor %r9, %r9
.L_update_r:
    cmp %r11, %r9
    jge .L_update_r_done
    movsd (%rcx,%r9,8), %xmm2
    movsd (%rsi,%r9,8), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, (%rcx,%r9,8)
    inc %r9
    jmp .L_update_r
    
.L_update_r_done:
    /* Compute rr_new = r.r */
    pxor %xmm1, %xmm1
    xor %r9, %r9
.L_compute_rr_new:
    cmp %r11, %r9
    jge .L_compute_rr_new_done
    movsd (%rcx,%r9,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    inc %r9
    jmp .L_compute_rr_new
    
.L_compute_rr_new_done:
    /* beta = rr_new / rr */
    movsd %xmm1, %xmm2
    divsd %xmm15, %xmm2      /* xmm2 = beta */
    
    /* p = r + beta*p */
    xor %r9, %r9
.L_update_p:
    cmp %r11, %r9
    jge .L_update_p_done
    movsd (%rcx,%r9,8), %xmm3
    movsd (%rdx,%r9,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rdx,%r9,8)
    inc %r9
    jmp .L_update_p
    
.L_update_p_done:
    /* rr = rr_new */
    movapd %xmm1, %xmm15
    
    inc %rax
    jmp .L_iter_loop
    
.L_iter_done:
    movsd %xmm15, %xmm0      /* return rr */
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Helper function: apply_a_internal
 * Input: rsi = input vector (x or p)
 *        rdi = output vector (q or temp)
 * Uses: r12 = nx, r13 = ny, r14 = nz, r11 = n, r10 = x
 */
apply_a_internal:
    push %rbp
    mov %rsp, %rbp
    
    xor %r8, %r8              /* i = 0 */
.L_a_i_loop:
    cmp %r12, %r8
    jge .L_a_i_done
    
    xor %r9, %r9              /* j = 0 */
.L_a_j_loop:
    cmp %r13, %r9
    jge .L_a_j_done
    
    xor %rax, %rax            /* k = 0 */
.L_a_k_loop:
    cmp %r14, %rax
    jge .L_a_k_done
    
    /* idx = (i*ny + j)*nz + k */
    mov %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    imul %r14, %rcx
    add %rax, %rcx
    
    /* Load u[i,j,k] * 6 */
    movsd (%rsi,%rcx,8), %xmm0
    mulsd .L_six(%rip), %xmm0
    
    /* Subtract u[i-1,j,k] */
    test %r8, %r8
    jz .L_skip_im1
    mov %r8, %rbx
    dec %rbx
    mov %rbx, %r11
    imul %r13, %r11
    add %r9, %r11
    imul %r14, %r11
    add %rax, %r11
    subsd (%rsi,%r11,8), %xmm0
.L_skip_im1:
    
    /* Subtract u[i+1,j,k] */
    mov %r8, %rbx
    inc %rbx
    cmp %r12, %rbx
    jge .L_skip_ip1
    mov %rbx, %r11
    imul %r13, %r11
    add %r9, %r11
    imul %r14, %r11
    add %rax, %r11
    subsd (%rsi,%r11,8), %xmm0
.L_skip_ip1:
    
    /* Subtract u[i,j-1,k] */
    test %r9, %r9
    jz .L_skip_jm1
    mov %r9, %rbx
    dec %rbx
    mov %r8, %r11
    imul %r13, %r11
    add %rbx, %r11
    imul %r14, %r11
    add %rax, %r11
    subsd (%rsi,%r11,8), %xmm0
.L_skip_jm1:
    
    /* Subtract u[i,j+1,k] */
    mov %r9, %rbx
    inc %rbx
    cmp %r13, %rbx
    jge .L_skip_jp1
    mov %r8, %r11
    imul %r13, %r11
    add %rbx, %r11
    imul %r14, %r11
    add %rax, %r11
    subsd (%rsi,%r11,8), %xmm0
.L_skip_jp1:
    
    /* Subtract u[i,j,k-1] */
    test %rax, %rax
    jz .L_skip_km1
    mov %rax, %rbx
    dec %rbx
    mov %r8, %r11
    imul %r13, %r11
    add %r9, %r11
    imul %r14, %r11
    add %rbx, %r11
    subsd (%rsi,%r11,8), %xmm0
.L_skip_km1:
    
    /* Subtract u[i,j,k+1] */
    mov %rax, %rbx
    inc %rbx
    cmp %r14, %rbx
    jge .L_skip_kp1
    mov %r8, %r11
    imul %r13, %r11
    add %r9, %r11
    imul %r14, %r11
    add %rbx, %r11
    subsd (%rsi,%r11,8), %xmm0
.L_skip_kp1:
    
    movsd %xmm0, (%rdi,%rcx,8)
    
    inc %rax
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
