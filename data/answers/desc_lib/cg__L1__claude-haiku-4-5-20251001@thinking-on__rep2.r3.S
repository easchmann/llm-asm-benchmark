.text
.globl cg

cg:
    push %rbp
    movq %rsp, %rbp
    subq $48, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work
    movq %rdi, %r12         # r12 = nx
    movq %rsi, %r13         # r13 = ny
    movq %rdx, %r14         # r14 = nz
    movq %rcx, %r15         # r15 = iters
    movq %r8, %r10          # r10 = b
    movq %r9, %r11          # r11 = x
    movq 16(%rbp), %rbx     # rbx = work
    
    # Calculate grid_size = nx * ny * nz
    movq %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    movq %rax, -8(%rbp)     # grid_size at [rbp-8]
    
    # Stack layout:
    # [rbp-8]: grid_size
    # [rbp-16]: rr
    # [rbp-24]: pq / beta
    # [rbp-32]: alpha
    # [rbp-40]: rr_new
    
    # Compute r = b - A(x) into work[0:grid_size]
    xorq %rcx, %rcx         # rcx = index
.L_compute_r:
    cmpq %rax, %rcx
    jge .L_compute_r_end
    
    # Extract (i, j, k) from index: index = (i*ny + j)*nz + k
    movq %rcx, %rsi
    xorq %rdx, %rdx
    movq %rsi, %rax
    divq %r14               # rax = (i*ny+j), rdx = k
    movq %rdx, %r9          # r9 = k
    
    movq %rax, %rsi
    xorq %rdx, %rdx
    movq %rsi, %rax
    divq %r13               # rax = i, rdx = j
    movq %rdx, %r8          # r8 = j
    movq %rax, %rdx         # rdx = i
    
    # Now: rdx=i, r8=j, r9=k
    
    movsd (%r11, %rcx, 8), %xmm0
    mulsd .LC6(%rip), %xmm0
    
    # x[i-1,j,k]
    testq %rdx, %rdx
    jz .Lskip_im
    movq %rdx, %rax
    decq %rax
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    subsd (%r11, %rax, 8), %xmm0
.Lskip_im:
    
    # x[i+1,j,k]
    movq %rdx, %rax
    incq %rax
    cmpq %r12, %rax
    jge .Lskip_ip
    movq %rdx, %rax
    incq %rax
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    subsd (%r11, %rax, 8), %xmm0
.Lskip_ip:
    
    # x[i,j-1,k]
    testq %r8, %r8
    jz .Lskip_jm
    movq %rdx, %rax
    imulq %r13, %rax
    movq %r8, %rsi
    decq %rsi
    addq %rsi, %rax
    imulq %r14, %rax
    addq %r9, %rax
    subsd (%r11, %rax, 8), %xmm0
.Lskip_jm:
    
    # x[i,j+1,k]
    movq %r8, %rax
    incq %rax
    cmpq %r13, %rax
    jge .Lskip_jp
    movq %rdx, %rax
    imulq %r13, %rax
    movq %r8, %rsi
    incq %rsi
    addq %rsi, %rax
    imulq %r14, %rax
    addq %r9, %rax
    subsd (%r11, %rax, 8), %xmm0
.Lskip_jp:
    
    # x[i,j,k-1]
    testq %r9, %r9
    jz .Lskip_km
    movq %rdx, %rax
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    movq %r9, %rsi
    decq %rsi
    addq %rsi, %rax
    subsd (%r11, %rax, 8), %xmm0
.Lskip_km:
    
    # x[i,j,k+1]
    movq %r9, %rax
    incq %rax
    cmpq %r14, %rax
    jge .Lskip_kp
    movq %rdx, %rax
    imulq %r13, %rax
    addq %r8, %rax
    imulq %r14, %rax
    movq %r9, %rsi
    incq %rsi
    addq %rsi, %rax
    subsd (%r11, %rax, 8), %xmm0
.Lskip_kp:
    
    # Now xmm0 = A(x)[rcx], compute r[rcx] = b[rcx] - A(x)[rcx]
    movsd (%r10, %rcx, 8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rbx, %rcx, 8)
    
    incq %rcx
    movq -8(%rbp), %rax
    jmp .L_compute_r
    
.L_compute_r_end:
    movq -8(%rbp), %rax     # rax = grid_size
    
    # Copy r to p: p = work[grid_size:2*grid_size]
    xorq %rcx, %rcx
.L_copy_r_to_p:
    cmpq %rax, %rcx
    jge .L_copy_r_to_p_end
    movsd (%rbx, %rcx, 8), %xmm0
    movq %rax, %rsi
    addq %rcx, %rsi
    movsd %xmm0, (%rbx, %rsi, 8)
    incq %rcx
    jmp .L_copy_r_to_p
.L_copy_r_to_p_end:
    
    # Compute rr = r.r
    xorq %rcx, %rcx
    xorpd %xmm0, %xmm0
.L_compute_rr:
    cmpq %rax, %rcx
    jge .L_compute_rr_end
    movsd (%rbx, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .L_compute_rr
.L_compute_rr_end:
    movsd %xmm0, -16(%rbp)
    
    # Main CG loop
    xorq %rcx, %rcx         # rcx = iteration counter
.L_cg_loop:
    cmpq %r15, %rcx
    jge .L_cg_loop_end
    
    # Compute q = A(p), store in work[2*grid_size:3*grid_size]
    xorq %r8, %r8           # r8 = index
.L_compute_q:
    cmpq %rax, %r8
    jge .L_compute_q_end
    
    movq %rax, %r10         # Save grid_size in r10
    
    # Extract (i, j, k) from r8
    movq %r8, %rax
    xorq %rdx, %rdx
    divq %r14
    movq %rdx, %rdi         # rdi = k
    
    movq %rax, %rsi
    xorq %rdx, %rdx
    divq %r13
    movq %rdx, %rsi         # rsi = j
    movq %rax, %rdx         # rdx = i
    
    # Compute A(p)[r8]
    movq %r10, %r9
    addq %r8, %r9           # r9 = grid_size + r8 (p offset)
    movsd (%rbx, %r9, 8), %xmm0
    mulsd .LC6(%rip), %xmm0
    
    # Apply stencil for p
    testq %rdx, %rdx
    jz .Lq_skip_im
    movq %rdx, %r9
    decq %r9
    imulq %r13, %r9
    addq %rsi, %r9
    imulq %r14, %r9
    addq %rdi, %r9
    addq %r10, %r9
    subsd (%rbx, %r9, 8), %xmm0
.Lq_skip_im:
    
    # x[i+1,j,k]
    movq %rdx, %r9
    incq %r9
    cmpq %r12, %r9
    jge .Lq_skip_ip
    decq %r9
    incq %r9
    imulq %r13, %r9
    addq %rsi, %r9
    imulq %r14, %r9
    addq %rdi, %r9
    addq %r10, %r9
    subsd (%rbx, %r9, 8), %xmm0
.Lq_skip_ip:
    
    # x[i,j-1,k]
    testq %rsi, %rsi
    jz .Lq_skip_jm
    movq %rdx, %r9
    imulq %r13, %r9
    movq %rsi, %rax
    decq %rax
    addq %rax, %r9
    imulq %r14, %r9
    addq %rdi, %r9
    addq %r10, %r9
    subsd (%rbx, %r9, 8), %xmm0
.Lq_skip_jm:
    
    # x[i,j+1,k]
    movq %rsi, %r9
    incq %r9
    cmpq %r13, %r9
    jge .Lq_skip_jp
    movq %rdx, %r9
    imulq %r13, %r9
    movq %rsi, %rax
    incq %rax
    addq %rax, %r9
    imulq %r14, %r9
    addq %rdi, %r9
    addq %r10, %r9
    subsd (%rbx, %r9, 8), %xmm0
.Lq_skip_jp:
    
    # x[i,j,k-1]
    testq %rdi, %rdi
    jz .Lq_skip_km
    movq %rdx, %r9
    imulq %r13, %r9
    addq %rsi, %r9
    imulq %r14, %r9
    movq %rdi, %rax
    decq %rax
    addq %rax, %r9
    addq %r10, %r9
    subsd (%rbx, %r9, 8), %xmm0
.Lq_skip_km:
    
    # x[i,j,k+1]
    movq %rdi, %r9
    incq %r9
    cmpq %r14, %r9
    jge .Lq_skip_kp
    movq %rdx, %r9
    imulq %r13, %r9
    addq %rsi, %r9
    imulq %r14, %r9
    movq %rdi, %rax
    incq %rax
    addq %rax, %r9
    addq %r10, %r9
    subsd (%rbx, %r9, 8), %xmm0
.Lq_skip_kp:
    
    # Store q[r8]
    movq %r10, %r9
    shlq $1, %r9
    addq %r8, %r9
    movsd %xmm0, (%rbx, %r9, 8)
    
    incq %r8
    movq -8(%rbp), %rax
    jmp .L_compute_q
    
.L_compute_q_end:
    # Compute alpha = rr / (p.q)
    xorq %r8, %r8
    xorpd %xmm0, %xmm0
.L_compute_pq:
    cmpq %rax, %r8
    jge .L_compute_pq_end
    movq %rax, %r9
    addq %r8, %r9           # p offset
    movsd (%rbx, %r9, 8), %xmm1
    movq %rax, %r10
    shlq $1, %r10
    addq %r8, %r10          # q offset
    mulsd (%rbx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_compute_pq
.L_compute_pq_end:
    movsd %xmm0, -24(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)  # alpha
    
    # x = x + alpha*p
    xorq %r8, %r8
.L_update_x:
    cmpq %rax, %r8
    jge .L_update_x_end
    movsd (%r11, %r8, 8), %xmm0
    movq %rax, %r9
    addq %r8, %r9           # p offset
    movsd (%rbx, %r9, 8), %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11, %r8, 8)
    incq %r8
    jmp .L_update_x
.L_update_x_end:
    
    # r = r - alpha*q
    xorq %r8, %r8
.L_update_r:
    cmpq %rax, %r8
    jge .L_update_r_end
    movsd (%rbx, %r8, 8), %xmm0
    movq %rax, %r9
    shlq $1, %r9
    addq %r8, %r9           # q offset
    movsd (%rbx, %r9, 8), %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %r8, 8)
    incq %r8
    jmp .L_update_r
.L_update_r_end:
    
    # rr_new = r.r
    xorq %r8, %r8
    xorpd %xmm0, %xmm0
.L_compute_rr_new:
    cmpq %rax, %r8
    jge .L_compute_rr_new_end
    movsd (%rbx, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_compute_rr_new
.L_compute_rr_new_end:
    movsd %xmm0, -40(%rbp)
    
    # beta = rr_new / rr
    movsd -40(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)  # beta
    movsd -40(%rbp), %xmm0
    movsd %xmm0, -16(%rbp)  # rr = rr_new
    
    # p = r + beta*p
    xorq %r8, %r8
.L_update_p:
    cmpq %rax, %r8
    jge .L_update_p_end
    movsd (%rbx, %r8, 8), %xmm0
    movq %rax, %r9
    addq %r8, %r9
    movsd (%rbx, %r9, 8), %xmm1
    movsd -24(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %r9, 8)
    incq %r8
    jmp .L_update_p
.L_update_p_end:
    
    incq %rcx
    jmp .L_cg_loop
    
.L_cg_loop_end:
    movsd -16(%rbp), %xmm0
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    leave
    ret

.LC6:
    .double 6.0
