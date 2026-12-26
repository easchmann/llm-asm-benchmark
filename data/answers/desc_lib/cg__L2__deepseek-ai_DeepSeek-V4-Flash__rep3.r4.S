.file "cg.s"
.text

/* Function: double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
   Arguments:
   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
   r8 = b, r9 = x, stack: 8(%rsp) = work
*/

.globl cg
.type cg, @function
cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp               /* alignment + local space */

    mov %rdi, %r10              /* nx */
    mov %rsi, %r11              /* ny */
    mov %rdx, %r12              /* nz */
    mov %rcx, %r13              /* iters */
    mov %r8, %r14               /* b */
    mov %r9, %r15               /* x */
    mov 16(%rbp), %rax          /* work */
    mov %rax, -8(%rbp)          /* save work pointer locally */

    /* Compute total number of points: nx*ny*nz */
    mov %r10, %rax
    imul %r11, %rax
    imul %r12, %rax
    mov %rax, %rbx              /* total points */

    /* If total points == 0 or iters == 0, return r.r computed directly? 
       Since iters==0 means return r0^T r0, we cannot just return 0.
       We must compute r = b - A*x and return dot(r,r). */
    test %rbx, %rbx
    jz .return_zero             /* If n==0, return 0 (but n>=1 per spec) */

    /* Set up pointers: r = work, p = work + n*8, Ap = work + 2*n*8 */
    mov -8(%rbp), %rdi          /* r = work */
    lea (%rdi, %rbx, 8), %rsi   /* p = work + n*8 */
    lea (%rsi, %rbx, 8), %rdx   /* Ap = work + 2n*8 */

    /* Save these pointers on stack */
    mov %rdi, -16(%rbp)
    mov %rsi, -24(%rbp)
    mov %rdx, -32(%rbp)

    /* Compute jz = nz, ky = ny*nz for neighbor calculation */
    mov %r12, %r8               /* jz = nz */
    mov %r11, %rax
    imul %r12, %rax
    mov %rax, %r9               /* ky = ny*nz */

    /* r = b - A*x */
    xor %eax, %eax              /* i = 0 */
.loop_init_r:
    cmp %rbx, %rax
    jge .init_done_r
    mov %rax, %rcx              /* original index */
    
    /* Compute A*x[i] */
    movsd (%r15, %rcx, 8), %xmm0
    mulsd .six(%rip), %xmm0     /* 6*x[i] */
    
    /* left neighbor: i-1 if col > 0 */
    mov %rcx, %rdx
    mov %rcx, %rax
    cqto
    idiv %r8                    /* divide by nz */
    mov %rdx, %rsi              /* col = i % nz */
    test %rsi, %rsi
    jz .skip_left
    mov %rcx, %rax
    dec %rax
    movsd (%r15, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_left:
    
    /* right neighbor: i+1 if col < nz-1 */
    mov %rcx, %rax
    cqto
    idiv %r8
    mov %rdx, %rsi              /* col */
    inc %rsi
    cmp %r8, %rsi
    jge .skip_right
    mov %rcx, %rax
    inc %rax
    movsd (%r15, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_right:
    
    /* up neighbor: i-jz if row > 0 */
    mov %rcx, %rax
    cqto
    idiv %r8
    mov %rax, %rsi              /* row = i / nz */
    test %rsi, %rsi
    jz .skip_up
    mov %rcx, %rax
    sub %r8, %rax
    movsd (%r15, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_up:
    
    /* down neighbor: i+jz if row < ny-1 */
    mov %rcx, %rax
    cqto
    idiv %r8
    mov %rax, %rsi              /* row */
    inc %rsi
    cmp %r11, %rsi
    jge .skip_down
    mov %rcx, %rax
    add %r8, %rax
    movsd (%r15, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_down:
    
    /* front neighbor: i-ky if depth > 0 */
    mov %rcx, %rax
    cqto
    idiv %r9
    mov %rax, %rsi              /* depth = i / ky */
    test %rsi, %rsi
    jz .skip_front
    mov %rcx, %rax
    sub %r9, %rax
    movsd (%r15, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_front:
    
    /* back neighbor: i+ky if depth < nx-1 */
    mov %rcx, %rax
    cqto
    idiv %r9
    mov %rax, %rsi              /* depth */
    inc %rsi
    cmp %r10, %rsi
    jge .skip_back
    mov %rcx, %rax
    add %r9, %rax
    movsd (%r15, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_back:
    
    /* r[i] = b[i] - A*x[i] */
    movsd (%r14, %rcx, 8), %xmm1
    subsd %xmm0, %xmm1
    mov -16(%rbp), %rdi
    movsd %xmm1, (%rdi, %rcx, 8)
    
    inc %rcx
    mov %rcx, %rax
    jmp .loop_init_r
.init_done_r:

    /* If iters == 0, return dot(r,r) */
    test %r13, %r13
    jz .compute_return_dot

    /* p = r */
    xor %eax, %eax
.loop_init_p:
    cmp %rbx, %rax
    jge .init_done_p
    mov -16(%rbp), %rdi
    movsd (%rdi, %rax, 8), %xmm0
    mov -24(%rbp), %rsi
    movsd %xmm0, (%rsi, %rax, 8)
    inc %rax
    jmp .loop_init_p
.init_done_p:
    
    /* Main CG loop */
.loop_cg:
    test %r13, %r13
    jz .done_cg_iterations
    
    /* Compute rr = r^T r */
    xor %eax, %eax
    xorpd %xmm0, %xmm0         /* rr accumulator */
.loop_dot_rr:
    cmp %rbx, %rax
    jge .dot_rr_done
    mov -16(%rbp), %rdi
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .loop_dot_rr
.dot_rr_done:
    movsd %xmm0, -40(%rbp)     /* save rr_prev */
    
    /* Compute Ap = A*p */
    xor %eax, %eax
.loop_ap:
    cmp %rbx, %rax
    jge .ap_done
    mov %rax, %rcx             /* original index */
    
    mov -24(%rbp), %rsi
    movsd (%rsi, %rcx, 8), %xmm0
    mulsd .six(%rip), %xmm0    /* 6*p[i] */
    
    /* left neighbor */
    mov %rcx, %rax
    cqto
    idiv %r8
    mov %rdx, %rdi             /* col */
    test %rdi, %rdi
    jz .ap_skip_left
    mov %rcx, %rax
    dec %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_left:
    
    /* right neighbor */
    mov %rcx, %rax
    cqto
    idiv %r8
    mov %rdx, %rdi             /* col */
    inc %rdi
    cmp %r8, %rdi
    jge .ap_skip_right
    mov %rcx, %rax
    inc %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_right:
    
    /* up neighbor */
    mov %rcx, %rax
    cqto
    idiv %r8
    mov %rax, %rdi             /* row */
    test %rdi, %rdi
    jz .ap_skip_up
    mov %rcx, %rax
    sub %r8, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_up:
    
    /* down neighbor */
    mov %rcx, %rax
    cqto
    idiv %r8
    mov %rax, %rdi             /* row */
    inc %rdi
    cmp %r11, %rdi
    jge .ap_skip_down
    mov %rcx, %rax
    add %r8, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_down:
    
    /* front neighbor */
    mov %rcx, %rax
    cqto
    idiv %r9
    mov %rax, %rdi             /* depth */
    test %rdi, %rdi
    jz .ap_skip_front
    mov %rcx, %rax
    sub %r9, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_front:
    
    /* back neighbor */
    mov %rcx, %rax
    cqto
    idiv %r9
    mov %rax, %rdi             /* depth */
    inc %rdi
    cmp %r10, %rdi
    jge .ap_skip_back
    mov %rcx, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_back:
    
    /* store Ap[i] */
    mov -32(%rbp), %rdx
    movsd %xmm0, (%rdx, %rcx, 8)
    mov %rcx, %rax
    inc %rax
    jmp .loop_ap
.ap_done:
    
    /* Compute pap = p^T Ap */
    xor %eax, %eax
    xorpd %xmm0, %xmm0         /* pap accumulator */
.loop_dot_pap:
    cmp %rbx, %rax
    jge .dot_pap_done
    mov -24(%rbp), %rsi
    movsd (%rsi, %rax, 8), %xmm1
    mov -32(%rbp), %rdx
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .loop_dot_pap
.dot_pap_done:
    
    /* alpha = rr_prev / pap */
    movsd -40(%rbp), %xmm1
    divsd %xmm0, %xmm1         /* alpha = rr_prev / pap */
    movsd %xmm1, -48(%rbp)     /* save alpha */
    
    /* x += alpha * p, r -= alpha * Ap */
    xor %eax, %eax
.loop_update:
    cmp %rbx, %rax
    jge .update_done
    movsd -48(%rbp), %xmm0     /* alpha */
    
    /* x[i] += alpha * p[i] */
    mov -24(%rbp), %rsi
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %rax, 8)
    
    /* r[i] -= alpha * Ap[i] */
    mov -32(%rbp), %rdx
    movsd (%rdx, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    mov -16(%rbp), %rdi
    movsd (%rdi, %rax, 8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rdi, %rax, 8)
    
    inc %rax
    jmp .loop_update
.update_done:
    
    /* Compute new_rr = r^T r */
    xor %eax, %eax
    xorpd %xmm0, %xmm0
.loop_new_rr:
    cmp %rbx, %rax
    jge .new_rr_done
    mov -16(%rbp), %rdi
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .loop_new_rr
.new_rr_done:
    
    /* beta = new_rr / rr_prev */
    movsd -40(%rbp), %xmm1
    divsd %xmm1, %xmm0         /* beta = new_rr / rr_prev */
    movsd %xmm0, -56(%rbp)     /* save beta */
    
    /* p = r + beta * p */
    xor %eax, %eax
.loop_update_p:
    cmp %rbx, %rax
    jge .update_p_done
    mov -16(%rbp), %rdi
    movsd (%rdi, %rax, 8), %xmm0   /* r[i] */
    mov -24(%rbp), %rsi
    movsd (%rsi, %rax, 8), %xmm1   /* p[i] */
    mulsd -56(%rbp), %xmm1         /* beta*p[i] */
    addsd %xmm1, %xmm0             /* r[i] + beta*p[i] */
    movsd %xmm0, (%rsi, %rax, 8)   /* p[i] = ... */
    inc %rax
    jmp .loop_update_p
.update_p_done:
    
    dec %r13
    jmp .loop_cg

.done_cg_iterations:
    /* Compute final r^T r */
.compute_return_dot:
    xor %eax, %eax
    xorpd %xmm0, %xmm0
.loop_final_rr:
    cmp %rbx, %rax
    jge .final_rr_done
    mov -16(%rbp), %rdi
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .loop_final_rr
.final_rr_done:
    jmp .return
    
.return_zero:
    xorpd %xmm0, %xmm0
    
.return:
    add $64, %rsp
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

/* Use an explicit end label for size computation */
.text
cg_end:
.size cg, cg_end - cg
.section .note.GNU-stack,"",@progbits
