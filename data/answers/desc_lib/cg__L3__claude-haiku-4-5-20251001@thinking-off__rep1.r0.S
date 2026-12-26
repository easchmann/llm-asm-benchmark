.text
.globl cg

# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
# rdi = nx, rsi = ny, rdx = nz, rcx = iters
# r8 = b, r9 = x, rsp+8 = work

cg:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Get work pointer
    mov 48(%rbp), %r10
    
    # Calculate grid size n = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r11
    
    # Set up work array pointers
    # r = work
    # p = work + n
    # Ap = work + 2n
    mov %r10, %r12
    lea (%r10, %r11, 8), %r13
    lea (%r13, %r11, 8), %r14
    
    # Save dimensions on stack
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    
    test %rcx, %rcx
    jz .final_compute
    
    # Initialize: r = b - A*x
    # First compute A*x into r14 (Ap)
    mov %r9, %r15
    call .compute_Ax
    
    # r = b - A*x
    xor %rbx, %rbx
.init_r_loop:
    cmp %rbx, %r11
    je .init_r_done
    vmovsd (%r8, %rbx, 8), %xmm0
    vsubsd (%r14, %rbx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12, %rbx, 8)
    add $1, %rbx
    jmp .init_r_loop
    
.init_r_done:
    # p = r
    xor %rbx, %rbx
.init_p_loop:
    cmp %rbx, %r11
    je .init_p_done
    vmovsd (%r12, %rbx, 8), %xmm0
    vmovsd %xmm0, (%r13, %rbx, 8)
    add $1, %rbx
    jmp .init_p_loop
    
.init_p_done:
    xor %r15, %r15
    
.cg_iter_loop:
    cmp %r15, %rcx
    je .cg_done
    
    # Compute r.r
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rbx, %rbx
.compute_rr1:
    cmp %rbx, %r11
    je .compute_rr1_done
    vmovsd (%r12, %rbx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $1, %rbx
    jmp .compute_rr1
.compute_rr1_done:
    vmovsd %xmm0, -32(%rbp)
    
    # Compute A*p into r14
    mov %r13, %r15
    call .compute_Ax
    
    # Compute p.(A*p)
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rbx, %rbx
.compute_pap:
    cmp %rbx, %r11
    je .compute_pap_done
    vmovsd (%r13, %rbx, 8), %xmm1
    vmulsd (%r14, %rbx, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $1, %rbx
    jmp .compute_pap
.compute_pap_done:
    vmovsd %xmm0, -40(%rbp)
    
    # alpha = r.r / p.Ap
    vmovsd -32(%rbp), %xmm0
    vmovsd -40(%rbp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -48(%rbp)
    
    # x = x + alpha*p
    xor %rbx, %rbx
.update_x:
    cmp %rbx, %r11
    je .update_x_done
    vmovsd (%r9, %rbx, 8), %xmm1
    vmovsd (%r13, %rbx, 8), %xmm2
    vmovsd -48(%rbp), %xmm0
    vfmadd213sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r9, %rbx, 8)
    add $1, %rbx
    jmp .update_x
.update_x_done:
    
    # r = r - alpha*Ap
    xor %rbx, %rbx
.update_r:
    cmp %rbx, %r11
    je .update_r_done
    vmovsd (%r12, %rbx, 8), %xmm1
    vmovsd (%r14, %rbx, 8), %xmm2
    vmovsd -48(%rbp), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12, %rbx, 8)
    add $1, %rbx
    jmp .update_r
.update_r_done:
    
    # Compute new r.r
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rbx, %rbx
.compute_rr2:
    cmp %rbx, %r11
    je .compute_rr2_done
    vmovsd (%r12, %rbx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $1, %rbx
    jmp .compute_rr2
.compute_rr2_done:
    vmovsd %xmm0, -56(%rbp)
    
    # beta = new_r.r / old_r.r
    vmovsd -56(%rbp), %xmm0
    vmovsd -32(%rbp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -32(%rbp)
    
    # p = r + beta*p
    xor %rbx, %rbx
.update_p:
    cmp %rbx, %r11
    je .update_p_done
    vmovsd (%r12, %rbx, 8), %xmm1
    vmovsd (%r13, %rbx, 8), %xmm2
    vmovsd -32(%rbp), %xmm0
    vfmadd213sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r13, %rbx, 8)
    add $1, %rbx
    jmp .update_p
.update_p_done:
    
    add $1, %r15
    jmp .cg_iter_loop
    
.cg_done:
.final_compute:
    # Final: r = b - A*x
    mov %r9, %r15
    call .compute_Ax
    
    # r = b - A*x
    xor %rbx, %rbx
.final_r_loop:
    cmp %rbx, %r11
    je .final_r_done
    vmovsd (%r8, %rbx, 8), %xmm0
    vsubsd (%r14, %rbx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12, %rbx, 8)
    add $1, %rbx
    jmp .final_r_loop
.final_r_done:
    
    # Compute final r.r
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rbx, %rbx
.final_rr_loop:
    cmp %rbx, %r11
    je .final_rr_done
    vmovsd (%r12, %rbx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $1, %rbx
    jmp .final_rr_loop
.final_rr_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $64, %rsp
    pop %rbp
    ret

# Helper: compute A*x and store in r14
# r15 = pointer to x (or p), r14 = output
# Uses: rdi=nx, rsi=ny, rdx=nz, r11=n
.compute_Ax:
    push %rbx
    
    xor %rax, %rax
.loop_i:
    cmp %rax, -8(%rbp)
    je .ax_done
    xor %rbx, %rbx
.loop_j:
    cmp %rbx, -16(%rbp)
    je .ax_j_next
    xor %rcx, %rcx
.loop_k:
    cmp %rcx, -24(%rbp)
    je .ax_k_next
    
    # Compute index (i,j,k): (i*ny+j)*nz+k
    mov %rax, %r8
    imul -16(%rbp), %r8
    add %rbx, %r8
    imul -24(%rbp), %r8
    add %rcx, %r8
    
    # Load u[i,j,k]
    vmovsd (%r15, %r8, 8), %xmm0
    vmulsd .const_6(%rip), %xmm0, %xmm7
    
    # Subtract u[i-1,j,k]
    cmp $0, %rax
    je .skip_im
    mov %rax, %r9
    sub $1, %r9
    imul -16(%rbp), %r9
    add %rbx, %r9
    imul -24(%rbp), %r9
    add %rcx, %r9
    vmovsd (%r15, %r9, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_im:
    
    # Subtract u[i+1,j,k]
    mov %rax, %r9
    add $1, %r9
    cmp %r9, -8(%rbp)
    je .skip_ip
    imul -16(%rbp), %r9
    add %rbx, %r9
    imul -24(%rbp), %r9
    add %rcx, %r9
    vmovsd (%r15, %r9, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_ip:
    
    # Subtract u[i,j-1,k]
    cmp $0, %rbx
    je .skip_jm
    mov %rax, %r9
    imul -16(%rbp), %r9
    mov %rbx, %r10
    sub $1, %r10
    add %r10, %r9
    imul -24(%rbp), %r9
    add %rcx, %r9
    vmovsd (%r15, %r9, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_jm:
    
    # Subtract u[i,j+1,k]
    mov %rbx, %r9
    add $1, %r9
    cmp %r9, -16(%rbp)
    je .skip_jp
    mov %rax, %r10
    imul -16(%rbp), %r10
    add %r9, %r10
    imul -24(%rbp), %r10
    add %rcx, %r10
    vmovsd (%r15, %r10, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_jp:
    
    # Subtract u[i,j,k-1]
    cmp $0, %rcx
    je .skip_km
    mov %rax, %r9
    imul -16(%rbp), %r9
    add %rbx, %r9
    imul -24(%rbp), %r9
    mov %rcx, %r10
    sub $1, %r10
    add %r10, %r9
    vmovsd (%r15, %r9, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_km:
    
    # Subtract u[i,j,k+1]
    mov %rcx, %r9
    add $1, %r9
    cmp %r9, -24(%rbp)
    je .skip_kp
    mov %rax, %r10
    imul -16(%rbp), %r10
    add %rbx, %r10
    imul -24(%rbp), %r10
    add %r9, %r10
    vmovsd (%r15, %r10, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_kp:
    
    # Store result
    vmovsd %xmm7, (%r14, %r8, 8)
    
    add $1, %rcx
    jmp .loop_k
.ax_k_next:
    add $1, %rbx
    jmp .loop_j
.ax_j_next:
    add $1, %rax
    jmp .loop_i
.ax_done:
    pop %rbx
    ret

.data
.const_6: .double 6.0
