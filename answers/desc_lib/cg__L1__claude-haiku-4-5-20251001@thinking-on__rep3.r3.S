.globl cg

cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp
    
    # Save arguments
    movq %rdi, 0(%rsp)             # nx
    movq %rsi, 8(%rsp)             # ny
    movq %rdx, 16(%rsp)            # nz
    movq %rcx, 24(%rsp)            # iters
    movq %r8, 32(%rsp)             # b
    movq %r9, 40(%rsp)             # x
    movq 16(%rbp), %rax
    movq %rax, 48(%rsp)            # work
    
    # Calculate n = nx*ny*nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 56(%rsp)            # n
    
    # Set up pointers
    movq 48(%rsp), %r12            # work
    movq %rax, %r13                # n
    movq %rax, %r14
    shlq $3, %r14                  # n*8
    movq %r14, %r15
    shlq $1, %r15                  # 2*n*8
    
    # Compute A(x) into q location
    movq 40(%rsp), %rdi            # x input
    leaq 0(%r12, %r15), %rsi       # q output
    leaq 0(%rsp), %rdx
    call compute_stencil
    
    # Compute r = b - A(x)
    movq 32(%rsp), %rax            # b
    leaq 0(%r12, %r15), %rcx       # q
    xorq %r8, %r8
    
    movq %r13, %r10
    subq $4, %r10                  # r10 = n - 4
    
.L_init_r_vec:
    cmpq %r10, %r8
    jg .L_init_r_scalar
    
    vmovupd 0(%rax, %r8, 8), %ymm0
    vmovupd 0(%rcx, %r8, 8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r12, %r8, 8)
    
    addq $4, %r8
    jmp .L_init_r_vec
    
.L_init_r_scalar:
    cmpq %r13, %r8
    jge .L_init_r_done
    movsd 0(%rax, %r8, 8), %xmm0
    subsd 0(%rcx, %r8, 8), %xmm0
    movsd %xmm0, 0(%r12, %r8, 8)
    incq %r8
    jmp .L_init_r_scalar
    
.L_init_r_done:
    
    # Copy r to p
    xorq %r8, %r8
    leaq 0(%r12, %r14), %rax
    
    movq %r13, %r10
    subq $4, %r10
    
.L_init_p_vec:
    cmpq %r10, %r8
    jg .L_init_p_scalar
    
    vmovupd 0(%r12, %r8, 8), %ymm0
    vmovupd %ymm0, 0(%rax, %r8, 8)
    
    addq $4, %r8
    jmp .L_init_p_vec
    
.L_init_p_scalar:
    cmpq %r13, %r8
    jge .L_init_p_done
    movsd 0(%r12, %r8, 8), %xmm0
    movsd %xmm0, 0(%rax, %r8, 8)
    incq %r8
    jmp .L_init_p_scalar
    
.L_init_p_done:
    
    # Compute rr = r.r
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r8, %r8
    
    movq %r13, %r10
    subq $4, %r10
    
.L_rr_vec:
    cmpq %r10, %r8
    jg .L_rr_scalar
    
    vmovupd 0(%r12, %r8, 8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    addq $4, %r8
    jmp .L_rr_vec
    
.L_rr_scalar:
    cmpq %r13, %r8
    jge .L_rr_sum
    movsd 0(%r12, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_rr_scalar
    
.L_rr_sum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
.L_rr_done:
    movsd %xmm0, 64(%rsp)
    
    # Main CG loop
    movq 24(%rsp), %rcx
    testq %rcx, %rcx
    jz .L_loop_done
    
.L_cg_loop:
    # Compute A(p)
    leaq 0(%r12, %r14), %rdi
    leaq 0(%r12, %r15), %rsi
    leaq 0(%rsp), %rdx
    call compute_stencil
    
    # Compute p.q
    leaq 0(%r12, %r14), %rax
    leaq 0(%r12, %r15), %rbx
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r8, %r8
    
    movq %r13, %r10
    subq $4, %r10
    
.L_pq_vec:
    cmpq %r10, %r8
    jg .L_pq_scalar
    
    vmovupd 0(%rax, %r8, 8), %ymm1
    vmovupd 0(%rbx, %r8, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    addq $4, %r8
    jmp .L_pq_vec
    
.L_pq_scalar:
    cmpq %r13, %r8
    jge .L_pq_sum
    movsd 0(%rax, %r8, 8), %xmm1
    mulsd 0(%rbx, %r8, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_pq_scalar
    
.L_pq_sum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
.L_pq_done:
    movsd 64(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)
    
    # x += alpha*p
    movq 40(%rsp), %rax
    leaq 0(%r12, %r14), %rbx
    movsd 72(%rsp), %xmm2
    xorq %r8, %r8
    
    movq %r13, %r10
    subq $4, %r10
    
.L_x_update_vec:
    cmpq %r10, %r8
    jg .L_x_update_scalar
    
    vmovupd 0(%rax, %r8, 8), %ymm0
    vmovupd 0(%rbx, %r8, 8), %ymm1
    vbroadcastsd %xmm2, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rax, %r8, 8)
    
    addq $4, %r8
    jmp .L_x_update_vec
    
.L_x_update_scalar:
    cmpq %r13, %r8
    jge .L_x_update_done
    movsd 0(%rax, %r8, 8), %xmm0
    movsd 0(%rbx, %r8, 8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rax, %r8, 8)
    incq %r8
    jmp .L_x_update_scalar
    
.L_x_update_done:
    
    # r -= alpha*q
    leaq 0(%r12, %r15), %rax
    movsd 72(%rsp), %xmm2
    xorq %r8, %r8
    
    movq %r13, %r10
    subq $4, %r10
    
.L_r_update_vec:
    cmpq %r10, %r8
    jg .L_r_update_scalar
    
    vmovupd 0(%r12, %r8, 8), %ymm0
    vmovupd 0(%rax, %r8, 8), %ymm1
    vbroadcastsd %xmm2, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r12, %r8, 8)
    
    addq $4, %r8
    jmp .L_r_update_vec
    
.L_r_update_scalar:
    cmpq %r13, %r8
    jge .L_r_update_done
    movsd 0(%r12, %r8, 8), %xmm0
    movsd 0(%rax, %r8, 8), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 0(%r12, %r8, 8)
    incq %r8
    jmp .L_r_update_scalar
    
.L_r_update_done:
    
    # Compute rr_new = r.r
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r8, %r8
    
    movq %r13, %r10
    subq $4, %r10
    
.L_rr_new_vec:
    cmpq %r10, %r8
    jg .L_rr_new_scalar
    
    vmovupd 0(%r12, %r8, 8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    addq $4, %r8
    jmp .L_rr_new_vec
    
.L_rr_new_scalar:
    cmpq %r13, %r8
    jge .L_rr_new_sum
    movsd 0(%r12, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_rr_new_scalar
    
.L_rr_new_sum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
.L_rr_new_done:
    movsd 64(%rsp), %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm0, 64(%rsp)
    
    # p = r + beta*p
    leaq 0(%r12, %r14), %rax
    xorq %r8, %r8
    
    movq %r13, %r10
    subq $4, %r10
    
.L_p_update_vec:
    cmpq %r10, %r8
    jg .L_p_update_scalar
    
    vmovupd 0(%r12, %r8, 8), %ymm0
    vmovupd 0(%rax, %r8, 8), %ymm1
    vbroadcastsd %xmm2, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rax, %r8, 8)
    
    addq $4, %r8
    jmp .L_p_update_vec
    
.L_p_update_scalar:
    cmpq %r13, %r8
    jge .L_p_update_done
    movsd 0(%r12, %r8, 8), %xmm0
    movsd 0(%rax, %r8, 8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rax, %r8, 8)
    incq %r8
    jmp .L_p_update_scalar
    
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
    decq %rax
    imulq %r13, %rax
    addq %r8, %rax
    incq %rax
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
.L_6: .double 6.0
