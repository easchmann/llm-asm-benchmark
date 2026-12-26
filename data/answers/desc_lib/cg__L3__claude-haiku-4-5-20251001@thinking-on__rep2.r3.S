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
    
    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work
    
    # Calculate n = nx*ny*nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r12          # r12 = n
    
    # Save parameters
    mov %rdi, %r13          # r13 = nx
    mov %rsi, %r14          # r14 = ny  
    mov %rdx, %r15          # r15 = nz
    mov %rcx, %r10          # r10 = iters (save for later)
    
    # Save pointers on stack
    mov %r8, -48(%rbp)      # b
    mov %r9, -56(%rbp)      # x
    mov 16(%rbp), %rbx      # rbx = work from stack
    mov %rbx, -64(%rbp)     # save work
    
    # Set up work array pointers
    mov %rbx, -72(%rbp)     # r = work+0
    lea (%rbx,%r12,8), %rax
    mov %rax, -80(%rbp)     # p = work+n*8
    lea (%rax,%r12,8), %rax
    mov %rax, -88(%rbp)     # Ap = work+2*n*8
    
    # Handle zero iterations
    test %r10, %r10
    jz .cg_ret_zero
    
    # Copy b to r: r = b
    mov -48(%rbp), %rsi     # rsi = b
    mov -72(%rbp), %rdi     # rdi = r
    mov %r12, %rcx          # count
.loop_copy_b:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .loop_copy_b
    
    # Apply Laplacian: r -= A*x
    mov -56(%rbp), %r8      # r8 = x
    mov -72(%rbp), %r9      # r9 = r
    
    # Compute stride for neighbors: stride_i = ny*nz
    mov %r14, %rax
    imul %r15, %rax
    mov %rax, -96(%rbp)     # stride_i
    
    # Loop through all grid points to compute A*x and subtract from r
    xor %rcx, %rcx          # i counter
.lapl_loop_i:
    cmp %rcx, %r13
    jge .lapl_done
    
    xor %r11, %r11          # j counter
.lapl_loop_j:
    cmp %r11, %r14
    jge .lapl_next_i
    
    xor %rbx, %rbx          # k counter
.lapl_loop_k:
    cmp %rbx, %r15
    jge .lapl_next_j
    
    # Compute linear index: (i*ny + j)*nz + k
    mov %rcx, %rax
    imul %r14, %rax
    add %r11, %rax
    imul %r15, %rax
    add %rbx, %rax          # rax = index
    
    # Compute 6*u - sum of neighbors
    movsd (%r8,%rax,8), %xmm0
    mulsd .const_6(%rip), %xmm0
    movsd %xmm0, %xmm1
    
    # Subtract neighbor at i-1
    cmp $0, %rcx
    je .skip_im1
    mov %rax, %rdx
    sub -96(%rbp), %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_im1:
    
    # Subtract neighbor at i+1
    mov %rcx, %rdx
    inc %rdx
    cmp %rdx, %r13
    jbe .skip_ip1
    mov %rax, %rdx
    add -96(%rbp), %rdx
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
    cmp $0, %rbx
    je .skip_km1
    mov %rax, %rdx
    dec %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_km1:
    
    # Subtract neighbor at k+1
    mov %rbx, %rdx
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
    
    inc %rbx
    jmp .lapl_loop_k
    
.lapl_next_j:
    inc %r11
    jmp .lapl_loop_j
    
.lapl_next_i:
    inc %rcx
    jmp .lapl_loop_i
    
.lapl_done:
    # p = r (copy)
    mov -72(%rbp), %rsi
    mov -80(%rbp), %rdi
    mov %r12, %rcx
.loop_p_eq_r:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .loop_p_eq_r
    
    # Main CG loop
    xor %rcx, %rcx          # iteration counter (in rcx now)
    
.cg_loop:
    cmp %rcx, %r10          # compare with iters count
    jge .cg_exit
    
    # Compute Ap = A*p
    mov -80(%rbp), %r8      # r8 = p (input)
    mov -88(%rbp), %r9      # r9 = Ap (output)
    mov %r12, %rax
    xor %rdx, %rdx
.clear_ap:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9,%rdx,8)
    add $8, %rdx
    cmp %rdx, %rax
    jne .clear_ap
    
    # Apply Laplacian to p
    xor %rdx, %rdx          # i
.lapl2_i:
    cmp %rdx, %r13
    jge .lapl2_done
    xor %r11, %r11          # j
.lapl2_j:
    cmp %r11, %r14
    jge .lapl2_ni
    xor %rbx, %rbx          # k
.lapl2_k:
    cmp %rbx, %r15
    jge .lapl2_nj
    
    mov %rdx, %rax
    imul %r14, %rax
    add %r11, %rax
    imul %r15, %rax
    add %rbx, %rax
    
    movsd (%r8,%rax,8), %xmm0
    mulsd .const_6(%rip), %xmm0
    movsd %xmm0, %xmm1
    
    cmp $0, %rdx
    je .skip2_im1
    mov %rax, %rcx
    sub -96(%rbp), %rcx
    movsd (%r8,%rcx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_im1:
    
    mov %rdx, %rcx
    inc %rcx
    cmp %rcx, %r13
    jbe .skip2_ip1
    mov %rax, %rcx
    add -96(%rbp), %rcx
    movsd (%r8,%rcx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_ip1:
    
    cmp $0, %r11
    je .skip2_jm1
    mov %rax, %rcx
    sub %r15, %rcx
    movsd (%r8,%rcx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_jm1:
    
    mov %r11, %rcx
    inc %rcx
    cmp %rcx, %r14
    jbe .skip2_jp1
    mov %rax, %rcx
    add %r15, %rcx
    movsd (%r8,%rcx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_jp1:
    
    cmp $0, %rbx
    je .skip2_km1
    mov %rax, %rcx
    dec %rcx
    movsd (%r8,%rcx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_km1:
    
    mov %rbx, %rcx
    inc %rcx
    cmp %rcx, %r15
    jbe .skip2_kp1
    mov %rax, %rcx
    inc %rcx
    movsd (%r8,%rcx,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_kp1:
    
    movsd %xmm1, (%r9,%rax,8)
    inc %rbx
    jmp .lapl2_k
.lapl2_nj:
    inc %r11
    jmp .lapl2_j
.lapl2_ni:
    inc %rdx
    jmp .lapl2_i
    
.lapl2_done:
    # Compute r.r
    xorpd %xmm2, %xmm2
    mov -72(%rbp), %rsi
    mov %r12, %rax
    xor %rdx, %rdx
.dot_rr:
    movsd (%rsi,%rdx,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm2
    add $8, %rdx
    cmp %rdx, %rax
    jne .dot_rr
    movsd %xmm2, -104(%rbp)
    
    # Compute p.Ap
    xorpd %xmm3, %xmm3
    mov -80(%rbp), %rsi
    mov -88(%rbp), %rdi
    mov %r12, %rax
    xor %rdx, %rdx
.dot_pAp:
    movsd (%rsi,%rdx,8), %xmm0
    mulsd (%rdi,%rdx,8), %xmm0
    addsd %xmm0, %xmm3
    add $8, %rdx
    cmp %rdx, %rax
    jne .dot_pAp
    movsd %xmm3, -112(%rbp)
    
    # alpha = r.r / p.Ap
    movsd -104(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)
    
    # x += alpha*p
    mov -56(%rbp), %rdi
    mov -80(%rbp), %rsi
    movsd %xmm0, %xmm4
    mov %r12, %rax
    xor %rdx, %rdx
.axpy_x:
    movsd (%rdi,%rdx,8), %xmm0
    movsd (%rsi,%rdx,8), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rdx,8)
    add $8, %rdx
    cmp %rdx, %rax
    jne .axpy_x
    
    # r -= alpha*Ap
    mov -72(%rbp), %rdi
    mov -88(%rbp), %rsi
    movsd -120(%rbp), %xmm4
    mov %r12, %rax
    xor %rdx, %rdx
.axpy_r:
    movsd (%rdi,%rdx,8), %xmm0
    movsd (%rsi,%rdx,8), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rdx,8)
    add $8, %rdx
    cmp %rdx, %rax
    jne .axpy_r
    
    # Compute new r.r
    xorpd %xmm5, %xmm5
    mov -72(%rbp), %rsi
    mov %r12, %rax
    xor %rdx, %rdx
.dot_rr_new:
    movsd (%rsi,%rdx,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm5
    add $8, %rdx
    cmp %rdx, %rax
    jne .dot_rr_new
    movsd %xmm5, -128(%rbp)
    
    # Check if this is last iteration
    mov %rcx, %rax
    inc %rax
    cmp %rax, %r10
    je .cg_next_iter
    
    # beta = new_r.r / old_r.r
    movsd -128(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -136(%rbp)
    
    # p = r + beta*p
    mov -80(%rbp), %rdi
    mov -72(%rbp), %rsi
    movsd %xmm0, %xmm6
    mov %r12, %rax
    xor %rdx, %rdx
.update_p:
    movsd (%rdi,%rdx,8), %xmm0
    mulsd %xmm6, %xmm0
    movsd (%rsi,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rdx,8)
    add $8, %rdx
    cmp %rdx, %rax
    jne .update_p
    
.cg_next_iter:
    inc %rcx
    jmp .cg_loop
    
.cg_exit:
    movsd -128(%rbp), %xmm0
    jmp .cg_ret
    
.cg_ret_zero:
    xorpd %xmm0, %xmm0
    
.cg_ret:
    add $128, %rsp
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
