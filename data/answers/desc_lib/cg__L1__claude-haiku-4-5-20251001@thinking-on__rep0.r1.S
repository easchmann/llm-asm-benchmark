.text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp
    
    # Save parameters on stack
    mov %rdi, -40(%rbp)  # nx
    mov %rsi, -48(%rbp)  # ny
    mov %rdx, -56(%rbp)  # nz
    mov %rcx, -64(%rbp)  # iters
    mov %r8, -72(%rbp)   # b
    mov %r9, -80(%rbp)   # x
    mov 16(%rbp), %rax
    mov %rax, -88(%rbp)  # work
    
    # Compute grid_size = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r10  # r10 = grid_size
    
    # Work array pointers
    mov -88(%rbp), %r11
    mov %r11, %r12  # r12 = r
    lea (%r11, %r10, 8), %r13  # r13 = p = work + grid_size*8
    lea (%r13, %r10, 8), %r14  # r14 = q = work + 2*grid_size*8
    
    # Compute A(x) into q, then r = b - q
    mov -80(%rbp), %r15  # r15 = x pointer
    xor %rax, %rax
.laplacian_x_loop:
    cmp %rax, %r10
    jge .laplacian_x_done
    
    # Compute (i,j,k) from index in rax
    mov %rax, %rbx       # rbx = index
    mov -56(%rbp), %rsi  # rsi = nz
    xor %rdx, %rdx
    div %rsi             # rax = index/nz, rdx = k
    mov %rdx, %rcx       # rcx = k
    
    mov -48(%rbp), %rsi  # rsi = ny
    xor %rdx, %rdx
    div %rsi             # rax = i, rdx = j
    mov %rax, %r8        # r8 = i
    mov %rdx, %r9        # r9 = j
    
    # Load x[index] * 6
    movsd (%r15, %rbx, 8), %xmm0
    mulsd .C6(%rip), %xmm0
    
    # Subtract left neighbor (i-1,j,k)
    test %r8, %r8
    jz .skip_l
    mov %r8, %rax
    dec %rax
    imul -48(%rbp), %rax
    add %r9, %rax
    imul -56(%rbp), %rax
    add %rcx, %rax
    subsd (%r15, %rax, 8), %xmm0
.skip_l:
    
    # Subtract right neighbor (i+1,j,k)
    mov %r8, %rax
    inc %rax
    cmp %rax, -40(%rbp)
    jle .skip_r
    dec %rax
    imul -48(%rbp), %rax
    add %r9, %rax
    imul -56(%rbp), %rax
    add %rcx, %rax
    subsd (%r15, %rax, 8), %xmm0
.skip_r:
    
    # Subtract front neighbor (i,j-1,k)
    test %r9, %r9
    jz .skip_f
    mov %r8, %rax
    imul -48(%rbp), %rax
    add %r9, %rax
    dec %rax
    imul -56(%rbp), %rax
    add %rcx, %rax
    subsd (%r15, %rax, 8), %xmm0
.skip_f:
    
    # Subtract back neighbor (i,j+1,k)
    mov %r9, %rax
    inc %rax
    cmp %rax, -48(%rbp)
    jle .skip_b
    dec %rax
    mov %r8, %rdx
    imul -48(%rbp), %rdx
    add %rax, %rdx
    imul -56(%rbp), %rdx
    add %rcx, %rdx
    subsd (%r15, %rdx, 8), %xmm0
.skip_b:
    
    # Subtract down neighbor (i,j,k-1)
    test %rcx, %rcx
    jz .skip_d
    mov %r8, %rax
    imul -48(%rbp), %rax
    add %r9, %rax
    imul -56(%rbp), %rax
    add %rcx, %rax
    dec %rax
    subsd (%r15, %rax, 8), %xmm0
.skip_d:
    
    # Subtract up neighbor (i,j,k+1)
    mov %rcx, %rax
    inc %rax
    cmp %rax, -56(%rbp)
    jle .skip_u
    dec %rax
    mov %r8, %rdx
    imul -48(%rbp), %rdx
    add %r9, %rdx
    imul -56(%rbp), %rdx
    add %rax, %rdx
    subsd (%r15, %rdx, 8), %xmm0
.skip_u:
    
    movsd %xmm0, (%r14, %rbx, 8)
    inc %rbx
    mov %rbx, %rax
    jmp .laplacian_x_loop
    
.laplacian_x_done:
    # Compute r = b - q
    xor %rax, %rax
.compute_r:
    cmp %rax, %r10
    jge .compute_r_done
    mov -72(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm0
    subsd (%r14, %rax, 8), %xmm0
    movsd %xmm0, (%r12, %rax, 8)
    inc %rax
    jmp .compute_r
    
.compute_r_done:
    # Copy r to p
    xor %rax, %rax
.copy_r_p:
    cmp %rax, %r10
    jge .copy_r_p_done
    movsd (%r12, %rax, 8), %xmm0
    movsd %xmm0, (%r13, %rax, 8)
    inc %rax
    jmp .copy_r_p
    
.copy_r_p_done:
    # Compute rr = r.r
    pxor %xmm0, %xmm0
    xor %rax, %rax
.dot_rr:
    cmp %rax, %r10
    jge .dot_rr_done
    movsd (%r12, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .dot_rr
    
.dot_rr_done:
    movsd %xmm0, -96(%rbp)
    
    # Main CG loop
    xor %rbx, %rbx
.cg_iteration:
    cmp %rbx, -64(%rbp)
    jge .cg_done
    
    # Compute q = A(p)
    mov %r13, %r15  # r15 = p pointer
    xor %rax, %rax
.laplacian_p_loop:
    cmp %rax, %r10
    jge .laplacian_p_done
    
    # Compute (i,j,k) from index in rax
    mov %rax, %rcx       # rcx = index (save)
    mov -56(%rbp), %rsi  # rsi = nz
    xor %rdx, %rdx
    div %rsi             # rax = index/nz, rdx = k
    mov %rdx, %r11       # r11 = k
    
    mov -48(%rbp), %rsi  # rsi = ny
    xor %rdx, %rdx
    div %rsi             # rax = i, rdx = j
    mov %rax, %r8        # r8 = i
    mov %rdx, %r9        # r9 = j
    
    movsd (%r15, %rcx, 8), %xmm0
    mulsd .C6(%rip), %xmm0
    
    test %r8, %r8
    jz .pl_skip_l
    mov %r8, %rax
    dec %rax
    imul -48(%rbp), %rax
    add %r9, %rax
    imul -56(%rbp), %rax
    add %r11, %rax
    subsd (%r15, %rax, 8), %xmm0
.pl_skip_l:
    
    mov %r8, %rax
    inc %rax
    cmp %rax, -40(%rbp)
    jle .pl_skip_r
    dec %rax
    imul -48(%rbp), %rax
    add %r9, %rax
    imul -56(%rbp), %rax
    add %r11, %rax
    subsd (%r15, %rax, 8), %xmm0
.pl_skip_r:
    
    test %r9, %r9
    jz .pl_skip_f
    mov %r8, %rax
    imul -48(%rbp), %rax
    add %r9, %rax
    dec %rax
    imul -56(%rbp), %rax
    add %r11, %rax
    subsd (%r15, %rax, 8), %xmm0
.pl_skip_f:
    
    mov %r9, %rax
    inc %rax
    cmp %rax, -48(%rbp)
    jle .pl_skip_b
    dec %rax
    mov %r8, %rdx
    imul -48(%rbp), %rdx
    add %rax, %rdx
    imul -56(%rbp), %rdx
    add %r11, %rdx
    subsd (%r15, %rdx, 8), %xmm0
.pl_skip_b:
    
    test %r11, %r11
    jz .pl_skip_d
    mov %r8, %rax
    imul -48(%rbp), %rax
    add %r9, %rax
    imul -56(%rbp), %rax
    add %r11, %rax
    dec %rax
    subsd (%r15, %rax, 8), %xmm0
.pl_skip_d:
    
    mov %r11, %rax
    inc %rax
    cmp %rax, -56(%rbp)
    jle .pl_skip_u
    dec %rax
    mov %r8, %rdx
    imul -48(%rbp), %rdx
    add %r9, %rdx
    imul -56(%rbp), %rdx
    add %rax, %rdx
    subsd (%r15, %rdx, 8), %xmm0
.pl_skip_u:
    
    movsd %xmm0, (%r14, %rcx, 8)
    inc %rcx
    mov %rcx, %rax
    jmp .laplacian_p_loop
    
.laplacian_p_done:
    # Compute p.q
    pxor %xmm0, %xmm0
    xor %rax, %rax
.dot_pq:
    cmp %rax, %r10
    jge .dot_pq_done
    movsd (%r13, %rax, 8), %xmm1
    mulsd (%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .dot_pq
    
.dot_pq_done:
    # alpha = rr / (p.q)
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -104(%rbp)
    
    # x += alpha * p
    xor %rax, %rax
.update_x:
    cmp %rax, %r10
    jge .update_x_done
    mov -80(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm0
    movsd (%r13, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rcx, %rax, 8)
    inc %rax
    jmp .update_x
    
.update_x_done:
    # r -= alpha * q
    xor %rax, %rax
.update_r_loop:
    cmp %rax, %r10
    jge .update_r_loop_done
    movsd (%r12, %rax, 8), %xmm0
    movsd (%r14, %rax, 8), %xmm2
    mulsd -104(%rbp), %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r12, %rax, 8)
    inc %rax
    jmp .update_r_loop
    
.update_r_loop_done:
    # rr_new = r.r
    pxor %xmm0, %xmm0
    xor %rax, %rax
.dot_rr_new:
    cmp %rax, %r10
    jge .dot_rr_new_done
    movsd (%r12, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .dot_rr_new
    
.dot_rr_new_done:
    movsd %xmm0, -112(%rbp)
    
    # beta = rr_new / rr
    movsd -96(%rbp), %xmm2
    divsd %xmm2, %xmm0
    movsd %xmm0, -120(%rbp)
    
    # p = r + beta * p
    xor %rax, %rax
.update_p:
    cmp %rax, %r10
    jge .update_p_done
    movsd (%r12, %rax, 8), %xmm0
    movsd (%r13, %rax, 8), %xmm1
    mulsd -120(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %rax, 8)
    inc %rax
    jmp .update_p
    
.update_p_done:
    # rr = rr_new
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)
    
    inc %rbx
    jmp .cg_iteration
    
.cg_done:
    movsd -96(%rbp), %xmm0
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.C6: .double 6.0
