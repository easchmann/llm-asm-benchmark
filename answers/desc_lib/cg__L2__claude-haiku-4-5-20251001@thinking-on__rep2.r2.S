.text
.globl cg

cg:
    # Arguments (System V x86-64):
    # rdi = nx, rsi = ny, rdx = nz, rcx = iters
    # r8 = b, r9 = x, [rsp+8] = work
    
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r10          # r10 = nx
    mov %rsi, %r11          # r11 = ny
    mov %rdx, %r12          # r12 = nz
    mov %rcx, %r13          # r13 = iters
    mov %r8, %r14           # r14 = b
    mov %r9, %rbx           # rbx = x
    mov 16(%rbp), %r15      # r15 = work (fixed from 56)
    
    # Compute n = nx * ny * nz
    mov %r10, %rax
    imul %r11, %rax
    imul %r12, %rax
    mov %rax, -8(%rbp)      # -8(%rbp) = n
    
    # Setup work array partitions (each is n doubles)
    mov %rax, %rcx
    imul $8, %rcx           # rcx = n * 8 (bytes)
    mov %r15, -16(%rbp)     # -16(%rbp) = r_ptr = work
    lea (%r15, %rcx), %rax
    mov %rax, -24(%rbp)     # -24(%rbp) = p_ptr
    lea (%r15, %rcx, 2), %rax
    mov %rax, -32(%rbp)     # -32(%rbp) = ap_ptr
    
    # Precompute step sizes
    mov %r11, %rax
    imul %r12, %rax
    mov %rax, -40(%rbp)     # -40(%rbp) = ny*nz
    mov %r12, -48(%rbp)     # -48(%rbp) = nz
    
    # r = b - A*x: first compute A*x into ap_array
    mov -32(%rbp), %rdi     # rdi = ap_ptr
    mov %rbx, %rsi          # rsi = x
    call apply_A
    
    # r = b - A*x (element-wise)
    mov -8(%rbp), %rcx      # rcx = n
    mov -16(%rbp), %r8      # r8 = r_ptr
    xor %rax, %rax
.L_init_r:
    cmp %rcx, %rax
    jge .L_init_r_done
    movsd (%r14, %rax, 8), %xmm0
    subsd (%rdi, %rax, 8), %xmm0
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .L_init_r
.L_init_r_done:
    
    # p = r (copy)
    mov -24(%rbp), %r9      # r9 = p_ptr
    mov -8(%rbp), %rcx
    xor %rax, %rax
.L_copy_p:
    cmp %rcx, %rax
    jge .L_copy_p_done
    movsd (%r8, %rax, 8), %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    inc %rax
    jmp .L_copy_p
.L_copy_p_done:
    
    # Main CG iteration loop
    xor %r15d, %r15d        # r15d = iter counter
.L_cg_iter:
    cmp %r13, %r15
    jge .L_cg_done
    
    # Compute A*p into ap_array
    mov -32(%rbp), %rdi
    mov -24(%rbp), %rsi
    call apply_A
    
    # rr = r·r
    mov -8(%rbp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.L_dot_rr:
    cmp %rcx, %rax
    jge .L_dot_rr_done
    movsd (%r8, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_dot_rr
.L_dot_rr_done:
    movsd %xmm0, -56(%rbp)  # rr
    
    # pAp = p·Ap
    mov -32(%rbp), %rdi
    mov -8(%rbp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.L_dot_pap:
    cmp %rcx, %rax
    jge .L_dot_pap_done
    movsd (%r9, %rax, 8), %xmm1
    mulsd (%rdi, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_dot_pap
.L_dot_pap_done:
    movsd %xmm0, -64(%rbp)  # pAp
    
    # alpha = rr / pAp
    movsd -56(%rbp), %xmm0
    divsd -64(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)  # alpha
    
    # x += alpha * p
    mov -8(%rbp), %rcx
    xor %rax, %rax
.L_upd_x:
    cmp %rcx, %rax
    jge .L_upd_x_done
    movsd (%rbx, %rax, 8), %xmm0
    movsd (%r9, %rax, 8), %xmm1
    mulsd -72(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %rax
    jmp .L_upd_x
.L_upd_x_done:
    
    # r -= alpha * Ap
    mov -8(%rbp), %rcx
    xor %rax, %rax
.L_upd_r:
    cmp %rcx, %rax
    jge .L_upd_r_done
    movsd (%r8, %rax, 8), %xmm0
    movsd (%rdi, %rax, 8), %xmm1
    mulsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .L_upd_r
.L_upd_r_done:
    
    # rr_new = r·r
    mov -8(%rbp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.L_dot_rr_new:
    cmp %rcx, %rax
    jge .L_dot_rr_new_done
    movsd (%r8, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_dot_rr_new
.L_dot_rr_new_done:
    movsd %xmm0, -80(%rbp)  # rr_new
    
    # beta = rr_new / rr
    movsd -80(%rbp), %xmm0
    divsd -56(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)  # reuse -72 for beta
    
    # p = r + beta * p
    mov -8(%rbp), %rcx
    xor %rax, %rax
.L_upd_p:
    cmp %rcx, %rax
    jge .L_upd_p_done
    movsd (%r8, %rax, 8), %xmm0
    movsd (%r9, %rax, 8), %xmm1
    mulsd -72(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    inc %rax
    jmp .L_upd_p
.L_upd_p_done:
    
    inc %r15d
    jmp .L_cg_iter
    
.L_cg_done:
    # Return r·r
    mov -8(%rbp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.L_final_rr:
    cmp %rcx, %rax
    jge .L_final_rr_done
    movsd (%r8, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_final_rr
.L_final_rr_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $80, %rsp
    pop %rbp
    ret

# apply_A: compute result = A * input
# rdi = output, rsi = input
# Uses: r10=nx, r11=ny, r12=nz, and local variables on stack
apply_A:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov -8(%rbp), %rcx      # rcx = n
    mov -40(%rbp), %r14     # r14 = ny*nz
    
    # Initialize output to 0
    xor %rax, %rax
.L_init_out:
    cmp %rcx, %rax
    jge .L_init_out_done
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rdi, %rax, 8)
    inc %rax
    jmp .L_init_out
.L_init_out_done:
    
    # Main 7-point stencil loop
    xor %r8, %r8            # r8 = i
.L_stencil_i:
    cmp %r10, %r8
    jge .L_stencil_done
    
    xor %r9, %r9            # r9 = j
.L_stencil_j:
    cmp %r11, %r9
    jge .L_stencil_i_next
    
    xor %r13, %r13          # r13 = k
.L_stencil_k:
    cmp %r12, %r13
    jge .L_stencil_j_next
    
    # Compute linear index: (i*ny + j)*nz + k
    mov %r8, %rax
    imul %r11, %rax
    add %r9, %rax
    imul %r12, %rax
    add %r13, %rax
    
    # result[idx] = 6*u[idx] - neighbors
    movsd (%rsi, %rax, 8), %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm0     # xmm0 = 6*u[idx]
    
    # Subtract u[i-1,j,k] if i > 0
    cmp $0, %r8
    je .L_skip_im1
    mov %rax, %r15
    sub %r14, %r15
    subsd (%rsi, %r15, 8), %xmm0
.L_skip_im1:
    
    # Subtract u[i+1,j,k] if i < nx-1
    mov %r8, %r15
    inc %r15
    cmp %r10, %r15
    jge .L_skip_ip1
    mov %rax, %r15
    add %r14, %r15
    subsd (%rsi, %r15, 8), %xmm0
.L_skip_ip1:
    
    # Subtract u[i,j-1,k] if j > 0
    cmp $0, %r9
    je .L_skip_jm1
    mov %rax, %r15
    sub %r12, %r15
    subsd (%rsi, %r15, 8), %xmm0
.L_skip_jm1:
    
    # Subtract u[i,j+1,k] if j < ny-1
    mov %r9, %r15
    inc %r15
    cmp %r11, %r15
    jge .L_skip_jp1
    mov %rax, %r15
    add %r12, %r15
    subsd (%rsi, %r15, 8), %xmm0
.L_skip_jp1:
    
    # Subtract u[i,j,k-1] if k > 0
    cmp $0, %r13
    je .L_skip_km1
    mov %rax, %r15
    dec %r15
    subsd (%rsi, %r15, 8), %xmm0
.L_skip_km1:
    
    # Subtract u[i,j,k+1] if k < nz-1
    mov %r13, %r15
    inc %r15
    cmp %r12, %r15
    jge .L_skip_kp1
    mov %rax, %r15
    add $1, %r15
    subsd (%rsi, %r15, 8), %xmm0
.L_skip_kp1:
    
    # Store result
    movsd %xmm0, (%rdi, %rax, 8)
    
    inc %r13
    jmp .L_stencil_k
    
.L_stencil_j_next:
    inc %r9
    jmp .L_stencil_j
    
.L_stencil_i_next:
    inc %r8
    jmp .L_stencil_i
    
.L_stencil_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
