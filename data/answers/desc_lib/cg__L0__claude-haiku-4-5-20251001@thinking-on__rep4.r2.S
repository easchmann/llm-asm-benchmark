.globl cg
.text

cg:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters in local variables
    mov %rdi, -8(%rbp)          # nx
    mov %rsi, -16(%rbp)         # ny
    mov %rdx, -24(%rbp)         # nz
    mov %rcx, -32(%rbp)         # iters
    mov %r8, -40(%rbp)          # b
    mov %r9, -48(%rbp)          # x
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)         # work
    
    # Calculate n = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, -64(%rbp)         # n
    
    # Set up work array pointers
    mov -56(%rbp), %rax
    mov %rax, -72(%rbp)         # r = work
    mov -64(%rbp), %rcx
    lea (%rax,%rcx,8), %rax
    mov %rax, -80(%rbp)         # p = work + n*8
    lea (%rax,%rcx,8), %rax
    mov %rax, -88(%rbp)         # q = work + 2*n*8
    
    # apply(nx, ny, nz, x, q)
    mov -8(%rbp), %r12          # r12 = nx
    mov -16(%rbp), %r13         # r13 = ny
    mov -24(%rbp), %r14         # r14 = nz
    mov -48(%rbp), %rax
    mov %rax, -96(%rbp)         # save x ptr for apply
    mov -88(%rbp), %rax
    mov %rax, -104(%rbp)        # save q ptr for apply
    xor %r15, %r15              # i = 0
    
.apply_i_loop_init:
    cmp %r12, %r15
    jge .apply_i_done_init
    xor %rbx, %rbx              # j = 0
    
.apply_j_loop_init:
    cmp %r13, %rbx
    jge .apply_j_done_init
    xor %r10, %r10              # k = 0
    
.apply_k_loop_init:
    cmp %r14, %r10
    jge .apply_k_done_init
    
    # Compute c = (i*ny + j)*nz + k
    mov %r15, %rax
    imul %r13, %rax
    add %rbx, %rax
    imul %r14, %rax
    add %r10, %rax
    
    # Load u[c] and compute stencil
    mov -96(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm0
    mulsd .LC0(%rip), %xmm0     # xmm0 = 6 * u[c]
    
    # Check i > 0
    test %r15, %r15
    jz .skip_i_minus_init
    mov %r13, %r8
    imul %r14, %r8              # r8 = ny*nz
    mov %rax, %r9
    sub %r8, %r9                # r9 = c - ny*nz
    mov -96(%rbp), %rdx
    movsd (%rdx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_i_minus_init:
    # Check i < nx-1
    mov %r15, %rcx
    inc %rcx
    cmp %r12, %rcx
    jge .skip_i_plus_init
    mov %r13, %r8
    imul %r14, %r8              # r8 = ny*nz
    mov %rax, %r9
    add %r8, %r9                # r9 = c + ny*nz
    mov -96(%rbp), %rdx
    movsd (%rdx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_i_plus_init:
    # Check j > 0
    test %rbx, %rbx
    jz .skip_j_minus_init
    mov %r14, %r8
    mov %rax, %r9
    sub %r8, %r9                # r9 = c - nz
    mov -96(%rbp), %rdx
    movsd (%rdx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_j_minus_init:
    # Check j < ny-1
    mov %rbx, %rcx
    inc %rcx
    cmp %r13, %rcx
    jge .skip_j_plus_init
    mov %r14, %r8
    mov %rax, %r9
    add %r8, %r9                # r9 = c + nz
    mov -96(%rbp), %rdx
    movsd (%rdx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_j_plus_init:
    # Check k > 0
    test %r10, %r10
    jz .skip_k_minus_init
    mov -96(%rbp), %rcx
    movsd -8(%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_k_minus_init:
    # Check k < nz-1
    mov %r10, %rcx
    inc %rcx
    cmp %r14, %rcx
    jge .skip_k_plus_init
    mov -96(%rbp), %rcx
    movsd 8(%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_k_plus_init:
    # Store in q[c]
    mov -104(%rbp), %rcx
    movsd %xmm0, (%rcx,%rax,8)
    
    inc %r10
    jmp .apply_k_loop_init
    
.apply_k_done_init:
    inc %rbx
    jmp .apply_j_loop_init
    
.apply_j_done_init:
    inc %r15
    jmp .apply_i_loop_init
    
.apply_i_done_init:
    # Initialize r = b - q, p = r
    mov -64(%rbp), %rcx         # n
    xor %rax, %rax
    mov -40(%rbp), %r8          # b
    mov -88(%rbp), %r9          # q
    mov -72(%rbp), %r10         # r
    mov -80(%rbp), %r11         # p
    
.init_loop:
    cmp %rcx, %rax
    jge .init_done
    movsd (%r8,%rax,8), %xmm0
    subsd (%r9,%rax,8), %xmm0
    movsd %xmm0, (%r10,%rax,8)
    movsd %xmm0, (%r11,%rax,8)
    inc %rax
    jmp .init_loop
    
.init_done:
    # Compute rr = dot(r, r)
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    mov -64(%rbp), %rcx
    mov -72(%rbp), %r8
    
.dot_rr_loop:
    cmp %rcx, %rax
    jge .dot_rr_done
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .dot_rr_loop
    
.dot_rr_done:
    movsd %xmm0, -112(%rbp)     # rr
    
    # Main CG loop
    xor %r15, %r15              # iteration counter
    
.cg_iter_loop:
    cmp -32(%rbp), %r15
    jge .cg_done
    
    # apply(nx, ny, nz, p, q)
    mov -8(%rbp), %r12
    mov -16(%rbp), %r13
    mov -24(%rbp), %r14
    mov -80(%rbp), %rax
    mov %rax, -96(%rbp)         # save p ptr for apply
    xor %r11, %r11              # i = 0
    
.apply_i_loop_p:
    cmp %r12, %r11
    jge .apply_i_done_p
    xor %rbx, %rbx              # j = 0
    
.apply_j_loop_p:
    cmp %r13, %rbx
    jge .apply_j_done_p
    xor %r10, %r10              # k = 0
    
.apply_k_loop_p:
    cmp %r14, %r10
    jge .apply_k_done_p
    
    # Compute c = (i*ny + j)*nz + k
    mov %r11, %rax
    imul %r13, %rax
    add %rbx, %rax
    imul %r14, %rax
    add %r10, %rax
    
    # Load p[c] and compute stencil
    mov -96(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm0
    mulsd .LC0(%rip), %xmm0
    
    test %r11, %r11
    jz .skip_i_minus_p
    mov %r13, %r8
    imul %r14, %r8
    mov %rax, %r9
    sub %r8, %r9
    mov -96(%rbp), %rdx
    movsd (%rdx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_i_minus_p:
    mov %r11, %rcx
    inc %rcx
    cmp %r12, %rcx
    jge .skip_i_plus_p
    mov %r13, %r8
    imul %r14, %r8
    mov %rax, %r9
    add %r8, %r9
    mov -96(%rbp), %rdx
    movsd (%rdx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_i_plus_p:
    test %rbx, %rbx
    jz .skip_j_minus_p
    mov %r14, %r8
    mov %rax, %r9
    sub %r8, %r9
    mov -96(%rbp), %rdx
    movsd (%rdx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_j_minus_p:
    mov %rbx, %rcx
    inc %rcx
    cmp %r13, %rcx
    jge .skip_j_plus_p
    mov %r14, %r8
    mov %rax, %r9
    add %r8, %r9
    mov -96(%rbp), %rdx
    movsd (%rdx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_j_plus_p:
    test %r10, %r10
    jz .skip_k_minus_p
    mov -96(%rbp), %rcx
    movsd -8(%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_k_minus_p:
    mov %r10, %rcx
    inc %rcx
    cmp %r14, %rcx
    jge .skip_k_plus_p
    mov -96(%rbp), %rcx
    movsd 8(%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_k_plus_p:
    mov -88(%rbp), %rcx
    movsd %xmm0, (%rcx,%rax,8)
    
    inc %r10
    jmp .apply_k_loop_p
    
.apply_k_done_p:
    inc %rbx
    jmp .apply_j_loop_p
    
.apply_j_done_p:
    inc %r11
    jmp .apply_i_loop_p
    
.apply_i_done_p:
    # Compute alpha = rr / dot(p, q)
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    mov -64(%rbp), %rcx
    mov -80(%rbp), %r8
    mov -88(%rbp), %r9
    
.dot_pq_loop:
    cmp %rcx, %rax
    jge .dot_pq_done
    movsd (%r8,%rax,8), %xmm1
    movsd (%r9,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .dot_pq_loop
    
.dot_pq_done:
    movsd -112(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp)     # alpha
    
    # Update x and r
    xor %rax, %rax
    mov -64(%rbp), %rcx
    mov -48(%rbp), %r8
    mov -80(%rbp), %r9
    mov -72(%rbp), %r10
    mov -88(%rbp), %r11
    movsd -120(%rbp), %xmm3
    
.update_xr_loop:
    cmp %rcx, %rax
    jge .update_xr_done
    movsd (%r8,%rax,8), %xmm0
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    
    movsd (%r10,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    inc %rax
    jmp .update_xr_loop
    
.update_xr_done:
    # Compute rr_new = dot(r, r)
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    mov -64(%rbp), %rcx
    mov -72(%rbp), %r8
    
.dot_rr_new_loop:
    cmp %rcx, %rax
    jge .dot_rr_new_done
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .dot_rr_new_loop
    
.dot_rr_new_done:
    movsd %xmm0, -128(%rbp)     # rr_new
    
    # Compute beta = rr_new / rr
    movsd -112(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)     # beta
    
    # Update rr
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -112(%rbp)
    
    # Update p = r + beta*p
    xor %rax, %rax
    mov -64(%rbp), %rcx
    mov -72(%rbp), %r8
    mov -80(%rbp), %r9
    movsd -120(%rbp), %xmm3
    
.update_p_loop:
    cmp %rcx, %rax
    jge .update_p_done
    movsd (%r9,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%r8,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rax,8)
    
    inc %rax
    jmp .update_p_loop
    
.update_p_done:
    inc %r15
    jmp .cg_iter_loop
    
.cg_done:
    # Return rr in xmm0
    movsd -112(%rbp), %xmm0
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $128, %rsp
    pop %rbp
    ret

.LC0:
    .double 6.0
