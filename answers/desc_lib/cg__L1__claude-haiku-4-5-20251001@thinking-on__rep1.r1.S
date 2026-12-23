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
    # 56:64 = n
    # 64:72 = ny*nz
    # 72:80 = rr
    
    movq %rdi, (%rsp)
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
    
    # Compute A(x)[r11]
    movq 40(%rsp), %rax
    movsd (%rax,%r11,8), %xmm0
    mulsd .LC0(%rip), %xmm0
    
    # Extract indices: k = idx % nz, j = (idx/nz) % ny, i = idx/(ny*nz)
    movq %r11, %rax
    xorq %rdx, %rdx
    movq 16(%rsp), %rcx
    divq %rcx
    movq %rdx, %r15             # r15 = k
    
    movq %rax, %rax
    xorq %rdx, %rdx
    movq 8(%rsp), %rcx
    divq %rcx
    movq %rax, %r12             # r12 = i
    movq %rdx, %r13             # r13 = j
    
    # Subtract neighbors
    movq 40(%rsp), %rax
    
    # Left neighbor (i-1,j,k)
    cmpq $0, %r12
    je .L_skip_left
    movq %r11, %rcx
    subq 64(%rsp), %rcx
    subsd (%rax,%rcx,8), %xmm0
.L_skip_left:
    
    # Right neighbor (i+1,j,k)
    movq %r12, %rcx
    incq %rcx
    cmpq (%rsp), %rcx
    jge .L_skip_right
    movq %r11, %rcx
    addq 64(%rsp), %rcx
    subsd (%rax,%rcx,8), %xmm0
.L_skip_right:
    
    # Front neighbor (i,j-1,k)
    cmpq $0, %r13
    je .L_skip_front
    movq %r11, %rcx
    subq 16(%rsp), %rcx
    subsd (%rax,%rcx,8), %xmm0
.L_skip_front:
    
    # Back neighbor (i,j+1,k)
    movq %r13, %rcx
    incq %rcx
    cmpq 8(%rsp), %rcx
    jge .L_skip_back
    movq %r11, %rcx
    addq 16(%rsp), %rcx
    subsd (%rax,%rcx,8), %xmm0
.L_skip_back:
    
    # Down neighbor (i,j,k-1)
    cmpq $0, %r15
    je .L_skip_down
    movq %r11, %rcx
    decq %rcx
    subsd (%rax,%rcx,8), %xmm0
.L_skip_down:
    
    # Up neighbor (i,j,k+1)
    movq %r15, %rcx
    incq %rcx
    cmpq 16(%rsp), %rcx
    jge .L_skip_up
    movq %r11, %rcx
    incq %rcx
    subsd (%rax,%rcx,8), %xmm0
.L_skip_up:
    
    # r[r11] = b[r11] - A(x)[r11]
    movq 32(%rsp), %rax
    subsd (%rax,%r11,8), %xmm0
    
    movq 48(%rsp), %rax
    movsd %xmm0, (%rax,%r11,8)
    
    incq %r11
    jmp .L_init_r
.L_init_r_end:
    
    # Copy r to p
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
    movq 56(%rsp), %rcx
    xorq %r11, %r11
.L_compute_q:
    cmpq %rcx, %r11
    jge .L_compute_q_end
    
    movq 48(%rsp), %rax
    leaq (%rax,%rcx,8), %r8      # r8 = p
    leaq (%r8,%rcx,8), %r9       # r9 = q
    
    # Compute A(p)[r11]
    movsd (%r8,%r11,8), %xmm0
    mulsd .LC0(%rip), %xmm0
    
    # Extract indices
    movq %r11, %rax
    xorq %rdx, %rdx
    movq 16(%rsp), %r14
    divq %r14
    movq %rdx, %r15
    
    movq %rax, %rax
    xorq %rdx, %rdx
    movq 8(%rsp), %r14
    divq %r14
    movq %rax, %r12
    movq %rdx, %r13
    
    # Subtract neighbors
    cmpq $0, %r12
    je .L_q_skip_left
    movq %r11, %rcx
    subq 64(%rsp), %rcx
    subsd (%r8,%rcx,8), %xmm0
.L_q_skip_left:
    
    movq %r12, %rcx
    incq %rcx
    cmpq (%rsp), %rcx
    jge .L_q_skip_right
    movq %r11, %rcx
    addq 64(%rsp), %rcx
    subsd (%r8,%rcx,8), %xmm0
.L_q_skip_right:
    
    cmpq $0, %r13
    je .L_q_skip_front
    movq %r11, %rcx
    subq 16(%rsp), %rcx
    subsd (%r8,%rcx,8), %xmm0
.L_q_skip_front:
    
    movq %r13, %rcx
    incq %rcx
    cmpq 8(%rsp), %rcx
    jge .L_q_skip_back
    movq %r11, %rcx
    addq 16(%rsp), %rcx
    subsd (%r8,%rcx,8), %xmm0
.L_q_skip_back:
    
    cmpq $0, %r15
    je .L_q_skip_down
    movq %r11, %rcx
    decq %rcx
    subsd (%r8,%rcx,8), %xmm0
.L_q_skip_down:
    
    movq %r15, %rcx
    incq %rcx
    cmpq 16(%rsp), %rcx
    jge .L_q_skip_up
    movq %r11, %rcx
    incq %rcx
    subsd (%r8,%rcx,8), %xmm0
.L_q_skip_up:
    
    movsd %xmm0, (%r9,%r11,8)
    
    incq %r11
    jmp .L_compute_q
.L_compute_q_end:
    
    # Compute dot products: p.q, r.q, r.r
    xorpd %xmm1, %xmm1          # p.q
    xorpd %xmm2, %xmm2          # r.q
    xorpd %xmm3, %xmm3          # r.r
    
    movq 48(%rsp), %rax
    leaq (%rax,%rcx,8), %r8
    leaq (%r8,%rcx,8), %r9
    
    xorq %r11, %r11
.L_dots:
    cmpq %rcx, %r11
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
    cmpq %rcx, %r11
    jge .L_update_xr_end
    
    movq 40(%rsp), %rax
    movq 48(%rsp), %rbx
    
    movsd (%rax,%r11,8), %xmm4
    movsd (%rbx,%r11,8), %xmm5
    movsd (%r8,%r11,8), %xmm6
    movsd (%r9,%r11,8), %xmm7
    
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, (%rax,%r11,8)
    
    mulsd %xmm0, %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm5, (%rbx,%r11,8)
    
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
    cmpq %rcx, %r11
    jge .L_update_p_end
    
    movq 48(%rsp), %rax
    leaq (%rax,%rcx,8), %rbx
    
    movsd (%rax,%r11,8), %xmm4
    movsd (%rbx,%r11,8), %xmm5
    
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rbx,%r11,8)
    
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
