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
    
    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work
    
    # Calculate n = nx*ny*nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r12           # r12 = n
    
    # Save grid parameters
    mov %rdi, %r13           # r13 = nx
    mov %rsi, %r14           # r14 = ny  
    mov %rdx, %r15           # r15 = nz
    
    # Save pointers on stack
    mov %r8, -8(%rbp)        # b
    mov %r9, -16(%rbp)       # x
    mov 16(%rbp), %rbx       # rbx = work
    
    # Set up work array pointers
    mov %rbx, -24(%rbp)      # r = work+0
    lea (%rbx,%r12,8), %rax
    mov %rax, -32(%rbp)      # p = work+n*8
    lea (%rax,%r12,8), %rax
    mov %rax, -40(%rbp)      # Ap = work+2*n*8
    
    # Handle zero iterations
    test %rcx, %rcx
    jz .cg_ret_zero
    mov %rcx, %rbx           # rbx = iters
    
    # Copy b to r: r = b
    mov -8(%rbp), %rsi       # rsi = b
    mov -24(%rbp), %rdi      # rdi = r
    mov %r12, %rcx           # count
.loop_copy_b:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .loop_copy_b
    
    # Apply Laplacian: r -= A*x
    mov -16(%rbp), %r8       # r8 = x (will use as input)
    mov -24(%rbp), %r9       # r9 = r (will accumulate A*x there first)
    
    # Compute stride for neighbors: stride_i = ny*nz
    mov %r14, %rax
    imul %r15, %rax
    mov %rax, -48(%rbp)      # stride_i = ny*nz
    
    # Loop through all grid points to compute A*x and subtract from r
    xor %r10, %r10           # i counter
.lapl_loop_i:
    cmp %r10, %r13
    jge .lapl_done
    
    xor %r11, %r11           # j counter
.lapl_loop_j:
    cmp %r11, %r14
    jge .lapl_next_i
    
    xor %rcx, %rcx           # k counter
.lapl_loop_k:
    cmp %rcx, %r15
    jge .lapl_next_j
    
    # Compute linear index: (i*ny + j)*nz + k
    mov %r10, %rax
    imul %r14, %rax
    add %r11, %rax
    imul %r15, %rax
    add %rcx, %rax           # rax = index
    
    # Compute 6*u - sum of neighbors
    movsd (%r8,%rax,8), %xmm0
    mulsd .const_6(%rip), %xmm0
    movsd %xmm0, %xmm1
    
    # Subtract neighbor at i-1
    cmp $0, %r10
    je .skip_im1
    mov %rax, %rdx
    sub -48(%rbp), %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_im1:
    
    # Subtract neighbor at i+1
    mov %r10, %rdx
    inc %rdx
    cmp %rdx, %r13
    jbe .skip_ip1
    mov %rax, %rdx
    add -48(%rbp), %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_ip1:
    
    # Subtract neighbor at j-1
    cmp $0, %r11
    je .skip_jm1
    mov %rax, %rdx
    sub %r15, %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_jm1:
    
    # Subtract neighbor at j+1
    mov %r11, %rdx
    inc %rdx
    cmp %rdx, %r14
    jbe .skip_jp1
    mov %rax, %rdx
    add %r15, %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_jp1:
    
    # Subtract neighbor at k-1
    cmp $0, %rcx
    je .skip_km1
    mov %rax, %rdx
    dec %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_km1:
    
    # Subtract neighbor at k+1
    mov %rcx, %rdx
    inc %rdx
    cmp %rdx, %r15
    jbe .skip_kp1
    mov %rax, %rdx
    inc %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_kp1:
    
    # r[index] -= A*x value
    mov %rax, %rdx
    movsd (%r9,%rdx,8), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rdx,8)
    
    inc %rcx
    jmp .lapl_loop_k
    
.lapl_next_j:
    inc %r11
    jmp .lapl_loop_j
    
.lapl_next_i:
    inc %r10
    jmp .lapl_loop_i
    
.lapl_done:
    # p = r (copy)
    mov -24(%rbp), %rsi
    mov -32(%rbp), %rdi
    mov %r12, %rcx
.loop_p_eq_r:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .loop_p_eq_r
    
    # Main CG loop
    xor %r10, %r10           # iteration counter
    
.cg_loop:
    cmp %r10, %rbx
    jge .cg_exit
    
    # Compute Ap = A*p
    mov -32(%rbp), %r8       # r8 = p (input)
    mov -40(%rbp), %r9       # r9 = Ap (output - reuse same loop)
    xor %r11, %r11           # clear Ap first
    mov %r12, %rcx
.clear_ap:
    movsd $0.0, %xmm0
    movsd %xmm0, (%r9)
    add $8, %r9
    dec %rcx
    jnz .clear_ap
    mov -40(%rbp), %r9
    
    # Apply Laplacian to p: similar loop
    xor %r10, %r10
.lapl2_i:
    cmp %r10, %r13
    jge .lapl2_done
    xor %r11, %r11
.lapl2_j:
    cmp %r11, %r14
    jge .lapl2_ni
    xor %rcx, %rcx
.lapl2_k:
    cmp %rcx, %r15
    jge .lapl2_nj
    
    mov %r10, %rax
    imul %r14, %rax
    add %r11, %rax
    imul %r15, %rax
    add %rcx, %rax
    
    movsd (%r8,%rax,8), %xmm0
    mulsd .const_6(%rip), %xmm0
    movsd %xmm0, %xmm1
    
    cmp $0, %r10
    je .skip2_im1
    mov %rax, %rdx
    sub -48(%rbp), %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_im1:
    
    mov %r10, %rdx
    inc %rdx
    cmp %rdx, %r13
    jbe .skip2_ip1
    mov %rax, %rdx
    add -48(%rbp), %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_ip1:
    
    cmp $0, %r11
    je .skip2_jm1
    mov %rax, %rdx
    sub %r15, %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_jm1:
    
    mov %r11, %rdx
    inc %rdx
    cmp %rdx, %r14
    jbe .skip2_jp1
    mov %rax, %rdx
    add %r15, %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_jp1:
    
    cmp $0, %rcx
    je .skip2_km1
    mov %rax, %rdx
    dec %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_km1:
    
    mov %rcx, %rdx
    inc %rdx
    cmp %rdx, %r15
    jbe .skip2_kp1
    mov %rax, %rdx
    inc %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_kp1:
    
    movsd %xmm1, (%r9,%rax,8)
    inc %rcx
    jmp .lapl2_k
.lapl2_nj:
    inc %r11
    jmp .lapl2_j
.lapl2_ni:
    inc %r10
    jmp .lapl2_i
    
.lapl2_done:
    # Compute r.r
    xorpd %xmm2, %xmm2
    mov -24(%rbp), %rsi
    mov %r12, %rcx
.dot_rr:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm2
    add $8, %rsi
    dec %rcx
    jnz .dot_rr
    movsd %xmm2, -56(%rbp)
    
    # Compute p.Ap
    xorpd %xmm3, %xmm3
    mov -32(%rbp), %rsi
    mov -40(%rbp), %rdi
    mov %r12, %rcx
.dot_pAp:
    movsd (%rsi), %xmm0
    mulsd (%rdi), %xmm0
    addsd %xmm0, %xmm3
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .dot_pAp
    movsd %xmm3, -64(%rbp)
    
    # alpha = r.r / p.Ap
    movsd -56(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)
    
    # x += alpha*p
    mov -16(%rbp), %rdi
    mov -32(%rbp), %rsi
    movsd %xmm0, %xmm4
    mov %r12, %rcx
.axpy_x:
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .axpy_x
    
    # r -= alpha*Ap
    mov -24(%rbp), %rdi
    mov -40(%rbp), %rsi
    movsd -72(%rbp), %xmm4
    mov %r12, %rcx
.axpy_r:
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .axpy_r
    
    # Compute new r.r
    xorpd %xmm5, %xmm5
    mov -24(%rbp), %rsi
    mov %r12, %rcx
.dot_rr_new:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm5
    add $8, %rsi
    dec %rcx
    jnz .dot_rr_new
    movsd %xmm5, -80(%rbp)
    
    # Update for next iteration if not last
    mov %r10, %rax
    inc %rax
    cmp %rax, %rbx
    je .cg_next_iter
    
    # beta = new_r.r / old_r.r
    movsd -80(%rbp), %xmm0
    movsd -56(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -88(%rbp)
    
    # p = r + beta*p
    mov -32(%rbp), %rdi
    mov -24(%rbp), %rsi
    movsd %xmm0, %xmm6
    mov %r12, %rcx
.update_p:
    movsd (%rdi), %xmm0
    mulsd %xmm6, %xmm0
    movsd (%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .update_p
    
.cg_next_iter:
    inc %r10
    jmp .cg_loop
    
.cg_exit:
    movsd -80(%rbp), %xmm0
    jmp .cg_ret
    
.cg_ret_zero:
    xorpd %xmm0, %xmm0
    
.cg_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.const_6:
    .double 6.0
