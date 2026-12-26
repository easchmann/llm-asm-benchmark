.globl cg
cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp
    
    # Stack layout (relative to %rsp):
    # 0:8   = nx
    # 8:16  = ny
    # 16:24 = nz
    # 24:32 = iters
    # 32:40 = b
    # 40:48 = x
    # 48:56 = work
    # 56:64 = n (total elements)
    # 64:72 = ny*nz
    # 72:80 = rr
    
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8, 32(%rsp)
    movq %r9, 40(%rsp)
    movq 16(%rbp), %rax
    movq %rax, 48(%rsp)
    
    # n = nx * ny * nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 56(%rsp)
    
    # ny_nz = ny * nz
    movq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 64(%rsp)
    
    # Initialize r = b - A(x)
    xorq %r11, %r11
.L_init_r:
    movq 56(%rsp), %rax
    cmpq %rax, %r11
    jge .L_init_r_end
    
    # Load b[r11] into xmm0
    movq 32(%rsp), %rax
    movsd (%rax,%r11,8), %xmm0
    
    # Compute A(x)[r11] in xmm1
    movq 40(%rsp), %rax
    movsd (%rax,%r11,8), %xmm1
    mulsd .LC0(%rip), %xmm1
    
    # Extract indices: k = idx % nz, j = (idx/nz) % ny, i = idx/(ny*nz)
    movq %r11, %r14
    xorq %rdx, %rdx
    movq 16(%rsp), %rcx
    divq %rcx
    movq %rdx, %r15             # r15 = k
    
    movq %r14, %rax
    imulq $0, %rdx
    movq $0, %rdx
    movq 16(%rsp), %rcx
    movq %r14, %rax
    movq %rax, %rbx
    movq 16(%rsp), %rcx
    xorq %rdx, %rdx
    divq %rcx
    movq %rax, %r10
    
    movq %r10, %rax
    xorq %rdx, %rdx
    movq 8(%rsp), %rcx
    divq %rcx
    movq %rax, %r12             # r12 = i
    movq %rdx, %r13             # r13 = j
    
    # Subtract neighbors from xmm1
    movq 40(%rsp), %rax
    
    # Left neighbor (i-1,j,k)
    cmpq $0, %r12
    je .L_init_skip_left
    movq %r11, %rbx
    subq 64(%rsp), %rbx
    subsd (%rax,%rbx,8), %xmm1
.L_init_skip_left:
    
    # Right neighbor (i+1,j,k)
    movq %r12, %rbx
    incq %rbx
    cmpq 0(%rsp), %rbx
    jge .L_init_skip_right
    movq %r11, %rbx
    addq 64(%rsp), %rbx
    subsd (%rax,%rbx,8), %xmm1
.L_init_skip_right:
    
    # Front neighbor (i,j-1,k)
    cmpq $0, %r13
    je .L_init_skip_front
    movq %r11, %rbx
    subq 16(%rsp), %rbx
    subsd (%rax,%rbx,8), %xmm1
.L_init_skip_front:
    
    # Back neighbor (i,j+1,k)
    movq %r13, %rbx
    incq %rbx
    cmpq 8(%rsp), %rbx
    jge .L_init_skip_back
    movq %r11, %rbx
    addq 16(%rsp), %rbx
    subsd (%rax,%rbx,8), %xmm1
.L_init_skip_back:
    
    # Down neighbor (i,j,k-1)
    cmpq $0, %r15
    je .L_init_skip_down
    movq %r11, %rbx
    decq %rbx
    subsd (%rax,%rbx,8), %xmm1
.L_init_skip_down:
    
    # Up neighbor (i,j,k+1)
    movq %r15, %rbx
    incq %rbx
    cmpq 16(%rsp), %rbx
    jge .L_init_skip_up
    movq %r11, %rbx
    incq %rbx
    subsd (%rax,%rbx,8), %xmm1
.L_init_skip_up:
    
    # r[r11] = b[r11] - A(x)[r11]
    subsd %xmm1, %xmm0
    
    movq 48(%rsp), %rax
    movsd %xmm0, (%rax,%r11,8)
    
    incq %r11
    jmp .L_init_r
.L_init_r_end:
    
    # Copy r to p (p is at offset n*8 from work)
    xorq %r11, %r11
    movq 56(%rsp), %rcx
.L_copy_rp:
    cmpq %rcx, %r11
    jge .L_copy_rp_end
    
    movq 48(%rsp), %rax
    movsd (%rax,%r11,8), %xmm0
    leaq (%rax,%rcx,8), %rbx
    movsd %xmm0, (%rbx,%r11,8)
    
    incq %r11
    jmp .L_copy_rp
.L_copy_rp_end:
    
    # Compute initial rr = r.r
    xorq %r11, %r11
    xorpd %xmm0, %xmm0
.L_rr_init:
    cmpq %rcx, %r11
    jge .L_rr_init_end
    
    movq 48(%rsp), %rax
    movsd (%rax,%r11,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .L_rr_init
.L_rr_init_end:
    movsd %xmm0, 72(%rsp)
    
    # Main CG loop
    xorq %r10, %r10
.L_cg_iter:
    movq 24(%rsp), %rax
    cmpq %rax, %r10
    jge .L_cg_iter_end
    
    # Compute q = A(p)
    movq 56(%rsp), %r14
    xorq %r11, %r11
.L_compute_q:
    cmpq %r14, %r11
    jge .L_compute_q_end
    
    movq 48(%rsp), %rax
    leaq (%rax,%r14,8), %r8
    leaq (%r8,%r14,8), %r9
    
    # Compute A(p)[r11] in xmm0
    movsd (%r8,%r11,8), %xmm0
    mulsd .LC0(%rip), %xmm0
    
    # Extract indices
    movq %r11, %rbx
    xorq %rdx, %rdx
    movq 16(%rsp), %rcx
    divq %rcx
    movq %rdx, %r15
    
    movq %rbx, %rax
    xorq %rdx, %rdx
    movq 8(%rsp), %rcx
    divq %rcx
    movq %rax, %r12
    movq %rdx, %r13
    
    # Subtract neighbors from xmm0
    cmpq $0, %r12
    je .L_q_skip_left
    movq %r11, %rbx
    subq 64(%rsp), %rbx
    subsd (%r8,%rbx,8), %xmm0
.L_q_skip_left:
    
    movq %r12, %rbx
    incq %rbx
    cmpq 0(%rsp), %rbx
    jge .L_q_skip_right
    movq %r11, %rbx
    addq 64(%rsp), %rbx
    subsd (%r8,%rbx,8), %xmm0
.L_q_skip_right:
    
    cmpq $0, %r13
    je .L_q_skip_front
    movq %r11, %rbx
    subq 16(%rsp), %rbx
    subsd (%r8,%rbx,8), %xmm0
.L_q_skip_front:
    
    movq %r13, %rbx
    incq %rbx
    cmpq 8(%rsp), %rbx
    jge .L_q_skip_back
    movq %r11, %rbx
    addq 16(%rsp), %rbx
    subsd (%r8,%rbx,8), %xmm0
.L_q_skip_back:
    
    cmpq $0, %r15
    je .L_q_skip_down
    movq %r11, %rbx
    decq %rbx
    subsd (%r8,%rbx,8), %xmm0
.L_q_skip_down:
    
    movq %r15, %rbx
    incq %rbx
    cmpq 16(%rsp), %rbx
    jge .L_q_skip_up
    movq %r11, %rbx
    incq %rbx
    subsd (%r8,%rbx,8), %xmm0
.L_q_skip_up:
    
    movsd %xmm0, (%r9,%r11,8)
    
    incq %r11
    jmp .L_compute_q
.L_compute_q_end:
    
    # Compute dot products
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    movq 48(%rsp), %rax
    leaq (%rax,%r14,8), %r8
    leaq (%r8,%r14,8), %r9
    
    xorq %r11, %r11
.L_dots:
    cmpq %r14, %r11
    jge .L_dots_end
    
    movsd (%r8,%r11,8), %xmm0
    movsd (%r9,%r11,8), %xmm4
    movsd (%rax,%r11,8), %xmm5
    
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm1
    
    movsd %xmm5, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm2
    
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm3
    
    incq %r11
    jmp .L_dots
.L_dots_end:
    
    # alpha = rr / (p.q)
    movsd 72(%rsp), %xmm0
    divsd %xmm1, %xmm0
    
    # x = x + alpha * p; r = r - alpha * q
    xorq %r11, %r11
.L_update_xr:
    cmpq %r14, %r11
    jge .L_update_xr_end
    
    movq 40(%rsp), %rax
    
    movsd (%rax,%r11,8), %xmm4
    movsd (%r8,%r11,8), %xmm6
    
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, (%rax,%r11,8)
    
    movsd (%rax,%r14,8), %xmm5
    movsd (%r9,%r11,8), %xmm7
    
    mulsd %xmm0, %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, (%rax,%r14,8)
    
    incq %r11
    jmp .L_update_xr
.L_update_xr_end:
    
    # beta = rr_new / rr
    movsd 72(%rsp), %xmm0
    movsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    
    # p = r + beta * p
    xorq %r11, %r11
.L_update_p:
    cmpq %r14, %r11
    jge .L_update_p_end
    
    movsd (%rax,%r11,8), %xmm4
    movsd (%r8,%r11,8), %xmm5
    
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r8,%r11,8)
    
    incq %r11
    jmp .L_update_p
.L_update_p_end:
    
    # rr = rr_new
    movsd %xmm3, 72(%rsp)
    
    incq %r10
    jmp .L_cg_iter
.L_cg_iter_end:
    
    # Return rr
    movsd 72(%rsp), %xmm0
    
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.LC0: .double 6.0
