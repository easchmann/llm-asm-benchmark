.globl cg

cg:
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 16(rbp)=work
    # Return: xmm0 = rr
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp
    
    # Save arguments
    movq %rdi, 0(%rsp)            # nx
    movq %rsi, 8(%rsp)            # ny
    movq %rdx, 16(%rsp)           # nz
    movq %rcx, 24(%rsp)           # iters
    movq %r8, 32(%rsp)            # b
    movq %r9, 40(%rsp)            # x
    movq 16(%rbp), %rax
    movq %rax, 48(%rsp)           # work
    
    # Calculate n = nx*ny*nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 56(%rsp)           # n
    
    # Set up pointers: r12=work, r13=n, r14=n*8, r15=2*n*8
    movq 48(%rsp), %r12
    movq %rax, %r13
    movq %rax, %r14
    shlq $3, %r14
    movq %r14, %r15
    shlq $1, %r15
    
    # Compute A(x) into q, then r = b - A(x), p = r
    movq %r9, %rdi
    leaq 0(%r12, %r15, 1), %rsi
    leaq 0(%rsp), %rdx
    call compute_stencil
    
    # Compute r = b - A(x)
    xorq %r8, %r8
.L_init_r:
    cmpq %r13, %r8
    jge .L_init_r_done
    movq 32(%rsp), %rax
    movsd 0(%rax, %r8, 8), %xmm0
    leaq 0(%r12, %r15, 1), %rcx
    subsd 0(%rcx, %r8, 8), %xmm0
    movsd %xmm0, 0(%r12, %r8, 8)
    incq %r8
    jmp .L_init_r
.L_init_r_done:
    
    # Copy r to p
    xorq %r8, %r8
.L_init_p:
    cmpq %r13, %r8
    jge .L_init_p_done
    movsd 0(%r12, %r8, 8), %xmm0
    leaq 0(%r12, %r14, 1), %rax
    movsd %xmm0, 0(%rax, %r8, 8)
    incq %r8
    jmp .L_init_p
.L_init_p_done:
    
    # Compute rr = r.r
    movsd .L_zero(%rip), %xmm0
    xorq %r8, %r8
.L_rr_loop:
    cmpq %r13, %r8
    jge .L_rr_done
    movsd 0(%r12, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_rr_loop
.L_rr_done:
    movsd %xmm0, 64(%rsp)
    
    # Main CG loop
    movq 24(%rsp), %rcx
    testq %rcx, %rcx
    jz .L_loop_done
    
.L_cg_loop:
    # Compute A(p) into q
    leaq 0(%r12, %r14, 1), %rdi
    leaq 0(%r12, %r15, 1), %rsi
    leaq 0(%rsp), %rdx
    call compute_stencil
    
    # Compute p.q
    movsd .L_zero(%rip), %xmm0
    xorq %r8, %r8
.L_pq_loop:
    cmpq %r13, %r8
    jge .L_pq_done
    leaq 0(%r12, %r14, 1), %rax
    movsd 0(%rax, %r8, 8), %xmm1
    leaq 0(%r12, %r15, 1), %rax
    mulsd 0(%rax, %r8, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_pq_loop
.L_pq_done:
    movsd 64(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)
    
    # x += alpha*p
    xorq %r8, %r8
.L_x_update:
    cmpq %r13, %r8
    jge .L_x_update_done
    movq 40(%rsp), %rax
    movsd 0(%rax, %r8, 8), %xmm0
    leaq 0(%r12, %r14, 1), %rbx
    movsd 0(%rbx, %r8, 8), %xmm1
    movsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rax, %r8, 8)
    incq %r8
    jmp .L_x_update
.L_x_update_done:
    
    # r -= alpha*q
    xorq %r8, %r8
.L_r_update:
    cmpq %r13, %r8
    jge .L_r_update_done
    movsd 0(%r12, %r8, 8), %xmm0
    leaq 0(%r12, %r15, 1), %rax
    movsd 0(%rax, %r8, 8), %xmm1
    movsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 0(%r12, %r8, 8)
    incq %r8
    jmp .L_r_update
.L_r_update_done:
    
    # Compute rr_new = r.r
    movsd .L_zero(%rip), %xmm0
    xorq %r8, %r8
.L_rr_new_loop:
    cmpq %r13, %r8
    jge .L_rr_new_done
    movsd 0(%r12, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_rr_new_loop
.L_rr_new_done:
    movsd 64(%rsp), %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm0, 64(%rsp)
    
    # p = r + beta*p
    xorq %r8, %r8
.L_p_update:
    cmpq %r13, %r8
    jge .L_p_update_done
    movsd 0(%r12, %r8, 8), %xmm0
    leaq 0(%r12, %r14, 1), %rax
    movsd 0(%rax, %r8, 8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rax, %r8, 8)
    incq %r8
    jmp .L_p_update
.L_p_update_done:
    
    decq %rcx
    jnz .L_cg_loop
    
.L_loop_done:
    movsd 64(%rsp), %xmm0
    
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

compute_stencil:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq 0(%rdx), %r12
    movq 8(%rdx), %r13
    movq 16(%rdx), %r14
    
    xorq %rbx, %rbx
.L_s_i:
    cmpq %r12, %rbx
    jge .L_s_i_done
    xorq %r8, %r8
.L_s_j:
    cmpq %r13, %r8
    jge .L_s_j_done
    xorq %r9, %r9
.L_s_k:
    cmpq %r14, %r9
    jge .L_s_k_done
    
    movq %rbx, %rax
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    movq %rax, %r10
    
    movsd 0(%rdi, %r10, 8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    cmpq $0, %rbx
    jle .L_s_skip_im1
    movq %rbx, %rax
    decq %rax
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    subsd 0(%rdi, %rax, 8), %xmm0
.L_s_skip_im1:
    
    movq %rbx, %rax
    incq %rax
    cmpq %r12, %rax
    jge .L_s_skip_ip1
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    subsd 0(%rdi, %rax, 8), %xmm0
.L_s_skip_ip1:
    
    cmpq $0, %r8
    jle .L_s_skip_jm1
    movq %rbx, %rax
    imulq %r13, %rax
    movq %r8, %rcx
    decq %rcx
    addq %rcx, %rax
    imulq %r14, %rax
    addq %r9, %rax
    subsd 0(%rdi, %rax, 8), %xmm0
.L_s_skip_jm1:
    
    movq %r8, %rcx
    incq %rcx
    cmpq %r13, %rcx
    jge .L_s_skip_jp1
    movq %rbx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    imulq %r14, %rax
    addq %r9, %rax
    subsd 0(%rdi, %rax, 8), %xmm0
.L_s_skip_jp1:
    
    cmpq $0, %r9
    jle .L_s_skip_km1
    movq %rbx, %rax
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    movq %r9, %rcx
    decq %rcx
    addq %rcx, %rax
    subsd 0(%rdi, %rax, 8), %xmm0
.L_s_skip_km1:
    
    movq %r9, %rcx
    incq %rcx
    cmpq %r14, %rcx
    jge .L_s_skip_kp1
    movq %rbx, %rax
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    subsd 0(%rdi, %rax, 8), %xmm0
.L_s_skip_kp1:
    
    movsd %xmm0, 0(%rsi, %r10, 8)
    
    incq %r9
    jmp .L_s_k
.L_s_k_done:
    incq %r8
    jmp .L_s_j
.L_s_j_done:
    incq %rbx
    jmp .L_s_i
.L_s_i_done:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.align 8
.L_zero: .double 0.0
.L_6: .double 6.0
