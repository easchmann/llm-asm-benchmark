.text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, -8(%rbp)      # nx
    mov %rsi, -16(%rbp)     # ny
    mov %rdx, -24(%rbp)     # nz
    mov %rcx, -32(%rbp)     # iters
    mov %r8, -40(%rbp)      # b
    mov %r9, -48(%rbp)      # x
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)     # work
    
    # Compute grid_size = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, -64(%rbp)     # grid_size
    
    # Compute stride_i = ny * nz
    mov %rsi, %rax
    imul %rdx, %rax
    mov %rax, -72(%rbp)     # stride_i
    
    # Set up array pointers
    mov -56(%rbp), %r11
    mov %r11, -80(%rbp)     # r_ptr
    mov -64(%rbp), %r10
    lea (%r11, %r10, 8), %r12
    mov %r12, -88(%rbp)     # p_ptr
    lea (%r12, %r10, 8), %r13
    mov %r13, -96(%rbp)     # q_ptr
    
    # Compute A(x) into q
    xor %r8, %r8
.laplacian_x:
    cmp %r8, -64(%rbp)
    jle .laplacian_x_done
    
    mov -48(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm0
    mulsd .LC0(%rip), %xmm0
    
    # Left neighbor (i-1): idx - stride_i
    mov -72(%rbp), %r9
    cmp %r8, %r9
    jg .lx_no_left
    mov %r8, %rax
    sub %r9, %rax
    subsd (%rcx, %rax, 8), %xmm0
.lx_no_left:
    
    # Right neighbor (i+1): idx + stride_i
    mov -64(%rbp), %rax
    sub -72(%rbp), %rax
    cmp %r8, %rax
    jle .lx_no_right
    mov %r8, %rax
    add -72(%rbp), %rax
    subsd (%rcx, %rax, 8), %xmm0
.lx_no_right:
    
    # Front neighbor (j-1): need (idx % stride_i) >= nz
    mov %r8, %rax
    xor %edx, %edx
    mov -72(%rbp), %r9
    div %r9
    mov -24(%rbp), %r10
    cmp %r10, %rdx
    jl .lx_no_front
    mov %r8, %rax
    sub -24(%rbp), %rax
    subsd (%rcx, %rax, 8), %xmm0
.lx_no_front:
    
    # Back neighbor (j+1): need (idx % stride_i) < (ny-1)*nz
    mov %r8, %rax
    xor %edx, %edx
    mov -72(%rbp), %r9
    div %r9
    mov -16(%rbp), %r10
    dec %r10
    imul -24(%rbp), %r10
    cmp %r10, %rdx
    jge .lx_no_back
    mov %r8, %rax
    add -24(%rbp), %rax
    subsd (%rcx, %rax, 8), %xmm0
.lx_no_back:
    
    # Down neighbor (k-1): need (idx % nz) > 0
    mov %r8, %rax
    xor %edx, %edx
    mov -24(%rbp), %r9
    div %r9
    test %rdx, %rdx
    jz .lx_no_down
    mov %r8, %rax
    dec %rax
    subsd (%rcx, %rax, 8), %xmm0
.lx_no_down:
    
    # Up neighbor (k+1): need (idx % nz) < nz-1
    mov %r8, %rax
    xor %edx, %edx
    mov -24(%rbp), %r9
    div %r9
    mov -24(%rbp), %r10
    dec %r10
    cmp %r10, %rdx
    jge .lx_no_up
    mov %r8, %rax
    inc %rax
    subsd (%rcx, %rax, 8), %xmm0
.lx_no_up:
    
    mov -96(%rbp), %r9
    movsd %xmm0, (%r9, %r8, 8)
    inc %r8
    jmp .laplacian_x
    
.laplacian_x_done:
    # r = b - A(x)
    xor %r8, %r8
.compute_r:
    cmp %r8, -64(%rbp)
    jle .compute_r_done
    mov -40(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm0
    mov -96(%rbp), %rax
    subsd (%rax, %r8, 8), %xmm0
    mov -80(%rbp), %rax
    movsd %xmm0, (%rax, %r8, 8)
    inc %r8
    jmp .compute_r
    
.compute_r_done:
    # p = r (copy)
    xor %r8, %r8
.copy_rp:
    cmp %r8, -64(%rbp)
    jle .copy_rp_done
    mov -80(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm0
    mov -88(%rbp), %rax
    movsd %xmm0, (%rax, %r8, 8)
    inc %r8
    jmp .copy_rp
    
.copy_rp_done:
    # rr = r.r
    pxor %xmm0, %xmm0
    xor %r8, %r8
.dot_rr:
    cmp %r8, -64(%rbp)
    jle .dot_rr_done
    mov -80(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    jmp .dot_rr
    
.dot_rr_done:
    movsd %xmm0, -104(%rbp)
    
    xor %r15, %r15
.iter:
    cmp %r15, -32(%rbp)
    jle .iter_done
    
    # q = A(p)
    xor %r8, %r8
.laplacian_p:
    cmp %r8, -64(%rbp)
    jle .laplacian_p_done
    
    mov -88(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm0
    mulsd .LC0(%rip), %xmm0
    
    mov -72(%rbp), %r9
    cmp %r8, %r9
    jg .lp_no_left
    mov %r8, %rax
    sub %r9, %rax
    subsd (%rcx, %rax, 8), %xmm0
.lp_no_left:
    
    mov -64(%rbp), %rax
    sub -72(%rbp), %rax
    cmp %r8, %rax
    jle .lp_no_right
    mov %r8, %rax
    add -72(%rbp), %rax
    subsd (%rcx, %rax, 8), %xmm0
.lp_no_right:
    
    mov %r8, %rax
    xor %edx, %edx
    mov -72(%rbp), %r9
    div %r9
    mov -24(%rbp), %r10
    cmp %r10, %rdx
    jl .lp_no_front
    mov %r8, %rax
    sub -24(%rbp), %rax
    subsd (%rcx, %rax, 8), %xmm0
.lp_no_front:
    
    mov %r8, %rax
    xor %edx, %edx
    mov -72(%rbp), %r9
    div %r9
    mov -16(%rbp), %r10
    dec %r10
    imul -24(%rbp), %r10
    cmp %r10, %rdx
    jge .lp_no_back
    mov %r8, %rax
    add -24(%rbp), %rax
    subsd (%rcx, %rax, 8), %xmm0
.lp_no_back:
    
    mov %r8, %rax
    xor %edx, %edx
    mov -24(%rbp), %r9
    div %r9
    test %rdx, %rdx
    jz .lp_no_down
    mov %r8, %rax
    dec %rax
    subsd (%rcx, %rax, 8), %xmm0
.lp_no_down:
    
    mov %r8, %rax
    xor %edx, %edx
    mov -24(%rbp), %r9
    div %r9
    mov -24(%rbp), %r10
    dec %r10
    cmp %r10, %rdx
    jge .lp_no_up
    mov %r8, %rax
    inc %rax
    subsd (%rcx, %rax, 8), %xmm0
.lp_no_up:
    
    mov -96(%rbp), %r9
    movsd %xmm0, (%r9, %r8, 8)
    inc %r8
    jmp .laplacian_p
    
.laplacian_p_done:
    # p.q
    pxor %xmm0, %xmm0
    xor %r8, %r8
.dot_pq:
    cmp %r8, -64(%rbp)
    jle .dot_pq_done
    mov -88(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm1
    mov -96(%rbp), %rax
    mulsd (%rax, %r8, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    jmp .dot_pq
    
.dot_pq_done:
    # alpha = rr / (p.q)
    movsd -104(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -112(%rbp)
    
    # x += alpha * p
    xor %r8, %r8
.update_x:
    cmp %r8, -64(%rbp)
    jle .update_x_done
    mov -48(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm0
    mov -88(%rbp), %rax
    movsd (%rax, %r8, 8), %xmm1
    mulsd -112(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    inc %r8
    jmp .update_x
    
.update_x_done:
    # r -= alpha * q
    xor %r8, %r8
.update_r:
    cmp %r8, -64(%rbp)
    jle .update_r_done
    mov -80(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm0
    mov -96(%rbp), %rax
    movsd (%rax, %r8, 8), %xmm1
    mulsd -112(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    inc %r8
    jmp .update_r
    
.update_r_done:
    # rr_new = r.r
    pxor %xmm0, %xmm0
    xor %r8, %r8
.dot_rr_new:
    cmp %r8, -64(%rbp)
    jle .dot_rr_new_done
    mov -80(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    jmp .dot_rr_new
    
.dot_rr_new_done:
    movsd %xmm0, -128(%rbp)
    
    # beta = rr_new / rr
    movsd -104(%rbp), %xmm1
    movsd -128(%rbp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)
    
    # p = r + beta * p
    xor %r8, %r8
.update_p:
    cmp %r8, -64(%rbp)
    jle .update_p_done
    mov -80(%rbp), %rcx
    movsd (%rcx, %r8, 8), %xmm0
    mov -88(%rbp), %rax
    movsd (%rax, %r8, 8), %xmm1
    mulsd -120(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rax, %r8, 8)
    inc %r8
    jmp .update_p
    
.update_p_done:
    # rr = rr_new
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -104(%rbp)
    
    inc %r15
    jmp .iter
    
.iter_done:
    movsd -104(%rbp), %xmm0
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $128, %rsp
    pop %rbp
    ret

.data
.LC0: .double 6.0
