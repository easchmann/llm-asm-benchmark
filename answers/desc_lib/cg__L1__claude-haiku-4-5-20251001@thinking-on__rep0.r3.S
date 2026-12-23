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
    sub $128, %rsp
    
    # Save parameters
    mov %rdi, -8(%rbp)   # nx
    mov %rsi, -16(%rbp)  # ny
    mov %rdx, -24(%rbp)  # nz
    mov %rcx, -32(%rbp)  # iters
    mov %r8, -40(%rbp)   # b
    mov %r9, -48(%rbp)   # x
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)  # work
    
    # Compute grid_size = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r10       # r10 = grid_size
    
    # Set up work array pointers
    mov -56(%rbp), %r12  # r12 = work base
    mov %r12, %r13       # r13 = r (at work + 0)
    lea (%r12, %r10, 8), %r14  # r14 = p (at work + grid_size*8)
    lea (%r14, %r10, 8), %r15  # r15 = temp/q (at work + 2*grid_size*8)
    
    # Helper macro-like: compute A(x) into r15
    # First: A(x) into r15, then r = b - A(x) into r13
    
    xor %rbx, %rbx  # rbx = loop counter
.compute_laplacian_x:
    cmp %rbx, %r10
    jge .laplacian_x_done
    
    # Compute (i,j,k) from index rbx
    mov %rbx, %rax
    mov -24(%rbp), %rcx  # nz
    xor %rdx, %rdx
    div %rcx
    mov %rdx, %r8        # k
    mov %rax, %rcx       # now rax = index / nz
    
    mov -16(%rbp), %rdx  # ny
    xor %rax, %rax
    mov %rcx, %rax
    xor %rdx, %rdx
    div -16(%rbp)        # divide by ny
    mov %rax, %r9        # i
    mov %rdx, %r11       # j
    
    # Load x[index] * 6
    mov -48(%rbp), %rcx  # x pointer
    movsd (%rcx, %rbx, 8), %xmm0
    mulsd .LC0(%rip), %xmm0  # multiply by 6.0
    
    # Subtract neighbors (with boundary checks)
    # Left: i-1,j,k
    test %r9, %r9
    jz .skip_xleft
    mov %r9, %rax
    dec %rax
    imul -16(%rbp), %rax
    add %r11, %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    subsd (%rcx, %rax, 8), %xmm0
.skip_xleft:
    
    # Right: i+1,j,k
    mov %r9, %rax
    inc %rax
    cmp %rax, -8(%rbp)
    jge .skip_xright
    imul -16(%rbp), %rax
    add %r11, %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    subsd (%rcx, %rax, 8), %xmm0
.skip_xright:
    
    # Front: i,j-1,k
    test %r11, %r11
    jz .skip_xfront
    mov %r9, %rax
    imul -16(%rbp), %rax
    add %r11, %rax
    dec %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    subsd (%rcx, %rax, 8), %xmm0
.skip_xfront:
    
    # Back: i,j+1,k
    mov %r11, %rax
    inc %rax
    cmp %rax, -16(%rbp)
    jge .skip_xback
    mov %r9, %rdx
    imul -16(%rbp), %rdx
    add %rax, %rdx
    imul -24(%rbp), %rdx
    add %r8, %rdx
    subsd (%rcx, %rdx, 8), %xmm0
.skip_xback:
    
    # Down: i,j,k-1
    test %r8, %r8
    jz .skip_xdown
    mov %r9, %rax
    imul -16(%rbp), %rax
    add %r11, %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    dec %rax
    subsd (%rcx, %rax, 8), %xmm0
.skip_xdown:
    
    # Up: i,j,k+1
    mov %r8, %rax
    inc %rax
    cmp %rax, -24(%rbp)
    jge .skip_xup
    mov %r9, %rdx
    imul -16(%rbp), %rdx
    add %r11, %rdx
    imul -24(%rbp), %rdx
    add %rax, %rdx
    subsd (%rcx, %rdx, 8), %xmm0
.skip_xup:
    
    movsd %xmm0, (%r15, %rbx, 8)
    inc %rbx
    jmp .compute_laplacian_x
    
.laplacian_x_done:
    # Compute r = b - A(x)
    xor %rbx, %rbx
.compute_r_loop:
    cmp %rbx, %r10
    jge .compute_r_done
    mov -40(%rbp), %rcx  # b
    movsd (%rcx, %rbx, 8), %xmm0
    subsd (%r15, %rbx, 8), %xmm0
    movsd %xmm0, (%r13, %rbx, 8)
    inc %rbx
    jmp .compute_r_loop
    
.compute_r_done:
    # Copy r to p
    xor %rbx, %rbx
.copy_loop:
    cmp %rbx, %r10
    jge .copy_done
    movsd (%r13, %rbx, 8), %xmm0
    movsd %xmm0, (%r14, %rbx, 8)
    inc %rbx
    jmp .copy_loop
    
.copy_done:
    # Compute rr = r . r
    pxor %xmm0, %xmm0
    xor %rbx, %rbx
.dot_rr_loop:
    cmp %rbx, %r10
    jge .dot_rr_loop_done
    movsd (%r13, %rbx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rbx
    jmp .dot_rr_loop
    
.dot_rr_loop_done:
    movsd %xmm0, -64(%rbp)  # rr
    
    # Main CG iteration loop
    xor %r12, %r12  # iteration counter
.cg_loop_start:
    cmp %r12, -32(%rbp)
    jge .cg_loop_end
    
    # Compute q = A(p)
    xor %rbx, %rbx
.compute_laplacian_p:
    cmp %rbx, %r10
    jge .laplacian_p_done
    
    mov %rbx, %rax
    mov -24(%rbp), %rcx
    xor %rdx, %rdx
    div %rcx
    mov %rdx, %r8
    mov %rax, %rcx
    
    mov -16(%rbp), %rdx
    xor %rax, %rax
    mov %rcx, %rax
    xor %rdx, %rdx
    div -16(%rbp)
    mov %rax, %r9
    mov %rdx, %r11
    
    movsd (%r14, %rbx, 8), %xmm0
    mulsd .LC0(%rip), %xmm0
    
    test %r9, %r9
    jz .skip_pleft
    mov %r9, %rax
    dec %rax
    imul -16(%rbp), %rax
    add %r11, %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    subsd (%r14, %rax, 8), %xmm0
.skip_pleft:
    
    mov %r9, %rax
    inc %rax
    cmp %rax, -8(%rbp)
    jge .skip_pright
    imul -16(%rbp), %rax
    add %r11, %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    subsd (%r14, %rax, 8), %xmm0
.skip_pright:
    
    test %r11, %r11
    jz .skip_pfront
    mov %r9, %rax
    imul -16(%rbp), %rax
    add %r11, %rax
    dec %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    subsd (%r14, %rax, 8), %xmm0
.skip_pfront:
    
    mov %r11, %rax
    inc %rax
    cmp %rax, -16(%rbp)
    jge .skip_pback
    mov %r9, %rdx
    imul -16(%rbp), %rdx
    add %rax, %rdx
    imul -24(%rbp), %rdx
    add %r8, %rdx
    subsd (%r14, %rdx, 8), %xmm0
.skip_pback:
    
    test %r8, %r8
    jz .skip_pdown
    mov %r9, %rax
    imul -16(%rbp), %rax
    add %r11, %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    dec %rax
    subsd (%r14, %rax, 8), %xmm0
.skip_pdown:
    
    mov %r8, %rax
    inc %rax
    cmp %rax, -24(%rbp)
    jge .skip_pup
    mov %r9, %rdx
    imul -16(%rbp), %rdx
    add %r11, %rdx
    imul -24(%rbp), %rdx
    add %rax, %rdx
    subsd (%r14, %rdx, 8), %xmm0
.skip_pup:
    
    movsd %xmm0, (%r15, %rbx, 8)
    inc %rbx
    jmp .compute_laplacian_p
    
.laplacian_p_done:
    # Compute p . q
    pxor %xmm0, %xmm0
    xor %rbx, %rbx
.dot_pq_loop:
    cmp %rbx, %r10
    jge .dot_pq_done
    movsd (%r14, %rbx, 8), %xmm1
    mulsd (%r15, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %rbx
    jmp .dot_pq_loop
    
.dot_pq_done:
    # alpha = rr / (p.q)
    movsd -64(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -72(%rbp)
    
    # x += alpha * p
    xor %rbx, %rbx
.update_x_loop:
    cmp %rbx, %r10
    jge .update_x_done
    mov -48(%rbp), %rcx
    movsd (%rcx, %rbx, 8), %xmm0
    movsd (%r14, %rbx, 8), %xmm2
    mulsd -72(%rbp), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rcx, %rbx, 8)
    inc %rbx
    jmp .update_x_loop
    
.update_x_done:
    # r -= alpha * q
    xor %rbx, %rbx
.update_r_loop:
    cmp %rbx, %r10
    jge .update_r_done
    movsd (%r13, %rbx, 8), %xmm0
    movsd (%r15, %rbx, 8), %xmm2
    mulsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r13, %rbx, 8)
    inc %rbx
    jmp .update_r_loop
    
.update_r_done:
    # rr_new = r . r
    pxor %xmm0, %xmm0
    xor %rbx, %rbx
.dot_rr_new_loop:
    cmp %rbx, %r10
    jge .dot_rr_new_done
    movsd (%r13, %rbx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rbx
    jmp .dot_rr_new_loop
    
.dot_rr_new_done:
    movsd %xmm0, -80(%rbp)  # rr_new
    
    # beta = rr_new / rr
    movsd -64(%rbp), %xmm2
    movsd -80(%rbp), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, -88(%rbp)  # beta
    
    # p = r + beta * p
    xor %rbx, %rbx
.update_p_loop:
    cmp %rbx, %r10
    jge .update_p_done
    movsd (%r13, %rbx, 8), %xmm0
    movsd (%r14, %rbx, 8), %xmm1
    mulsd -88(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14, %rbx, 8)
    inc %rbx
    jmp .update_p_loop
    
.update_p_done:
    # rr = rr_new
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)
    
    inc %r12
    jmp .cg_loop_start
    
.cg_loop_end:
    movsd -64(%rbp), %xmm0
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.LC0: .double 6.0
