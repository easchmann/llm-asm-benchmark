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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Calculate total grid size: nx*ny*nz */
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    /* rax = total size = nx*ny*nz */
    
    mov 16(%rbp), %r10      /* r10 = work pointer */
    
    /* Use work array layout:
       work[0:n) = r
       work[n:2n) = p
       work[2n:3n) = q */
    
    mov %r10, %r11          /* r11 = r pointer */
    lea (%r10,%rax,8), %r12 /* r12 = p pointer = work + n*8 */
    mov %rax, %r13
    sal $4, %r13
    add %r10, %r13          /* r13 = q pointer = work + 2n*8 */
    
    /* First compute A(x) and store in q temporarily */
    call apply_a
    
    /* r = b - A(x): r[i] = b[i] - q[i] */
    xor %r14, %r14          /* r14 = loop counter */
.L_init_r:
    cmp %rax, %r14
    jge .L_init_r_done
    movsd (%r8,%r14,8), %xmm0
    subsd (%r13,%r14,8), %xmm0
    movsd %xmm0, (%r11,%r14,8)
    inc %r14
    jmp .L_init_r
    
.L_init_r_done:
    /* p = r */
    xor %r14, %r14
.L_init_p:
    cmp %rax, %r14
    jge .L_init_p_done
    movsd (%r11,%r14,8), %xmm0
    movsd %xmm0, (%r12,%r14,8)
    inc %r14
    jmp .L_init_p
    
.L_init_p_done:
    /* Compute rr = r.r */
    pxor %xmm0, %xmm0       /* rr accumulator */
    xor %r14, %r14
.L_compute_rr:
    cmp %rax, %r14
    jge .L_compute_rr_done
    movsd (%r11,%r14,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %r14
    jmp .L_compute_rr
    
.L_compute_rr_done:
    movsd %xmm0, %xmm15     /* xmm15 = rr (current) */
    
    /* Main iteration loop */
    xor %r14, %r14          /* r14 = iteration counter */
.L_iter_loop:
    cmp %rcx, %r14
    jge .L_iter_done
    
    /* q = A(p) */
    mov %r12, %r9           /* temporarily use r9 as input to apply_a */
    xchg %r13, %r9          /* swap to use q as output */
    call apply_a
    xchg %r13, %r9
    
    /* Compute p.q */
    pxor %xmm1, %xmm1
    xor %r15, %r15
.L_compute_pq:
    cmp %rax, %r15
    jge .L_compute_pq_done
    movsd (%r12,%r15,8), %xmm2
    movsd (%r13,%r15,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %r15
    jmp .L_compute_pq
    
.L_compute_pq_done:
    /* alpha = rr / (p.q) */
    movsd %xmm15, %xmm0
    divsd %xmm1, %xmm0     /* xmm0 = alpha */
    
    /* x = x + alpha*p */
    xor %r15, %r15
.L_update_x:
    cmp %rax, %r15
    jge .L_update_x_done
    movsd (%r9,%r15,8), %xmm2
    movsd (%r12,%r15,8), %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%r15,8)
    inc %r15
    jmp .L_update_x
    
.L_update_x_done:
    /* r = r - alpha*q */
    xor %r15, %r15
.L_update_r:
    cmp %rax, %r15
    jge .L_update_r_done
    movsd (%r11,%r15,8), %xmm2
    movsd (%r13,%r15,8), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%r15,8)
    inc %r15
    jmp .L_update_r
    
.L_update_r_done:
    /* Compute rr_new = r.r */
    pxor %xmm1, %xmm1
    xor %r15, %r15
.L_compute_rr_new:
    cmp %rax, %r15
    jge .L_compute_rr_new_done
    movsd (%r11,%r15,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    inc %r15
    jmp .L_compute_rr_new
    
.L_compute_rr_new_done:
    /* beta = rr_new / rr */
    movsd %xmm1, %xmm2
    divsd %xmm15, %xmm2    /* xmm2 = beta */
    
    /* p = r + beta*p */
    xor %r15, %r15
.L_update_p:
    cmp %rax, %r15
    jge .L_update_p_done
    movsd (%r11,%r15,8), %xmm3
    movsd (%r12,%r15,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r12,%r15,8)
    inc %r15
    jmp .L_update_p
    
.L_update_p_done:
    /* rr = rr_new */
    movsd %xmm1, %xmm15
    
    inc %r14
    jmp .L_iter_loop
    
.L_iter_done:
    movsd %xmm15, %xmm0    /* return rr */
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Helper function: apply_a
 * Input: r9 = x (input vector)
 * Output: r13 = result (A(x))
 * Uses: rax = size, rdi = nx, rsi = ny, rdx = nz
 * Scratch: all other registers
 */
apply_a:
    push %rbp
    mov %rsp, %rbp
    
    xor %r14, %r14          /* i = 0 */
.L_a_i_loop:
    cmp %rdi, %r14
    jge .L_a_i_done
    
    xor %r15, %r15          /* j = 0 */
.L_a_j_loop:
    cmp %rsi, %r15
    jge .L_a_j_done
    
    xor %rbx, %rbx          /* k = 0 */
.L_a_k_loop:
    cmp %rdx, %rbx
    jge .L_a_k_done
    
    /* idx = (i*ny + j)*nz + k */
    mov %r14, %rcx
    imul %rsi, %rcx
    add %r15, %rcx
    imul %rdx, %rcx
    add %rbx, %rcx
    
    /* Load u[i,j,k] * 6 */
    movsd (%r9,%rcx,8), %xmm0
    mulsd .L_six(%rip), %xmm0
    
    /* Subtract neighbors */
    /* u[i-1,j,k] */
    cmp $0, %r14
    je .L_skip_im1
    mov %r14, %r10
    dec %r10
    mov %r10, %r11
    imul %rsi, %r11
    add %r15, %r11
    imul %rdx, %r11
    add %rbx, %r11
    subsd (%r9,%r11,8), %xmm0
.L_skip_im1:
    
    /* u[i+1,j,k] */
    mov %r14, %r10
    inc %r10
    cmp %rdi, %r10
    jge .L_skip_ip1
    mov %r10, %r11
    imul %rsi, %r11
    add %r15, %r11
    imul %rdx, %r11
    add %rbx, %r11
    subsd (%r9,%r11,8), %xmm0
.L_skip_ip1:
    
    /* u[i,j-1,k] */
    cmp $0, %r15
    je .L_skip_jm1
    mov %r15, %r10
    dec %r10
    mov %r14, %r11
    imul %rsi, %r11
    add %r10, %r11
    imul %rdx, %r11
    add %rbx, %r11
    subsd (%r9,%r11,8), %xmm0
.L_skip_jm1:
    
    /* u[i,j+1,k] */
    mov %r15, %r10
    inc %r10
    cmp %rsi, %r10
    jge .L_skip_jp1
    mov %r14, %r11
    imul %rsi, %r11
    add %r10, %r11
    imul %rdx, %r11
    add %rbx, %r11
    subsd (%r9,%r11,8), %xmm0
.L_skip_jp1:
    
    /* u[i,j,k-1] */
    cmp $0, %rbx
    je .L_skip_km1
    mov %rbx, %r10
    dec %r10
    mov %r14, %r11
    imul %rsi, %r11
    add %r15, %r11
    imul %rdx, %r11
    add %r10, %r11
    subsd (%r9,%r11,8), %xmm0
.L_skip_km1:
    
    /* u[i,j,k+1] */
    mov %rbx, %r10
    inc %r10
    cmp %rdx, %r10
    jge .L_skip_kp1
    mov %r14, %r11
    imul %rsi, %r11
    add %r15, %r11
    imul %rdx, %r11
    add %r10, %r11
    subsd (%r9,%r11,8), %xmm0
.L_skip_kp1:
    
    movsd %xmm0, (%r13,%rcx,8)
    
    inc %rbx
    jmp .L_a_k_loop
    
.L_a_k_done:
    inc %r15
    jmp .L_a_j_loop
    
.L_a_j_done:
    inc %r14
    jmp .L_a_i_loop
    
.L_a_i_done:
    pop %rbp
    ret

.data
.L_six:
    .double 6.0
