.text
.globl cg

# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
# rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x, stack+8 = work

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Get work pointer from stack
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
    mov %r10, %r12        # r12 = r
    lea (%r10, %r11, 8), %r13   # r13 = p
    lea (%r13, %r11, 8), %r14   # r14 = Ap
    
    # Save dimensions and other values on stack
    sub $32, %rsp
    mov %rdi, -8(%rbp)    # nx
    mov %rsi, -16(%rbp)   # ny
    mov %rdx, -24(%rbp)   # nz
    mov %rcx, -32(%rbp)   # iters
    
    # Check if iters == 0
    test %rcx, %rcx
    jz .final_compute
    
    # Initialize: r = b - A*x, p = r
    # First compute A*x into r14 (Ap), with input from x (r9)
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
    mov -32(%rbp), %rcx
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
    # xmm0 now has r.r, save it
    vmovsd %xmm0, -40(%rbp)
    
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
    # xmm0 now has p.Ap, save it
    vmovsd %xmm0, -48(%rbp)
    
    # alpha = r.r / p.Ap
    vmovsd -40(%rbp), %xmm0
    vmovsd -48(%rbp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -56(%rbp)
    
    # x = x + alpha*p
    xor %rbx, %rbx
.update_x:
    cmp %rbx, %r11
    je .update_x_done
    vmovsd (%r9, %rbx, 8), %xmm1
    vmovsd (%r13, %rbx, 8), %xmm2
    vmovsd -56(%rbp), %xmm0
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
    vmovsd -56(%rbp), %xmm0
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
    vmovsd %xmm0, -64(%rbp)
    
    # beta = new_r.r / old_r.r
    vmovsd -64(%rbp), %xmm0
    vmovsd -40(%rbp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -40(%rbp)
    
    # p = r + beta*p
    xor %rbx, %rbx
.update_p:
    cmp %rbx, %r11
    je .update_p_done
    vmovsd (%r12, %rbx, 8), %xmm1
    vmovsd (%r13, %rbx, 8), %xmm2
    vmovsd -40(%rbp), %xmm0
    vfmadd213sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r13, %rbx, 8)
    add $1, %rbx
    jmp .update_p
.update_p_done:
    
    add $1, %r15
    jmp .cg_iter_loop
    
.cg_done:
.final_compute:
    # Final: compute A*x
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
    # xmm0 has the final result
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper: compute A*x and store in r14
# r15 = pointer to input vector (x or p)
# r14 = output vector
# Uses: r11=n
# Reads from stack: -8(%rbp)=nx, -16(%rbp)=ny, -24(%rbp)=nz
.compute_Ax:
    push %rbx
    push %rcx
    
    xor %rax, %rax
.loop_i:
    mov -8(%rbp), %r10
    cmp %rax, %r10
    je .ax_done
    xor %rbx, %rbx
.loop_j:
    mov -16(%rbp), %r10
    cmp %rbx, %r10
    je .ax_j_next
    xor %rcx, %rcx
.loop_k:
    mov -24(%rbp), %r10
    cmp %rcx, %r10
    je .ax_k_next
    
    # Compute index (i,j,k): (i*ny+j)*nz+k
    mov %rax, %r8
    mov -16(%rbp), %r10
    imul %r10, %r8
    add %rbx, %r8
    mov -24(%rbp), %r10
    imul %r10, %r8
    add %rcx, %r8
    
    # Load u[i,j,k]
    vmovsd (%r15, %r8, 8), %xmm0
    vmulsd .const_6(%rip), %xmm0, %xmm7
    
    # Subtract u[i-1,j,k]
    cmp $0, %rax
    je .skip_im
    mov %rax, %r9
    sub $1, %r9
    mov -16(%rbp), %r10
    imul %r10, %r9
    add %rbx, %r9
    mov -24(%rbp), %r10
    imul %r10, %r9
    add %rcx, %r9
    vmovsd (%r15, %r9, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_im:
    
    # Subtract u[i+1,j,k]
    mov %rax, %r9
    add $1, %r9
    mov -8(%rbp), %r10
    cmp %r9, %r10
    je .skip_ip
    mov -16(%rbp), %r10
    imul %r10, %r9
    add %rbx, %r9
    mov -24(%rbp), %r10
    imul %r10, %r9
    add %rcx, %r9
    vmovsd (%r15, %r9, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_ip:
    
    # Subtract u[i,j-1,k]
    cmp $0, %rbx
    je .skip_jm
    mov %rax, %r9
    mov -16(%rbp), %r10
    imul %r10, %r9
    add %rbx, %r9
    sub $1, %r9
    mov -24(%rbp), %r10
    imul %r10, %r9
    add %rcx, %r9
    vmovsd (%r15, %r9, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_jm:
    
    # Subtract u[i,j+1,k]
    mov %rbx, %r9
    add $1, %r9
    mov -16(%rbp), %r10
    cmp %r9, %r10
    je .skip_jp
    mov %rax, %r10
    mov -16(%rbp), %r9
    imul %r9, %r10
    mov %rbx, %r9
    add $1, %r9
    add %r9, %r10
    mov -24(%rbp), %r9
    imul %r9, %r10
    add %rcx, %r10
    vmovsd (%r15, %r10, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_jp:
    
    # Subtract u[i,j,k-1]
    cmp $0, %rcx
    je .skip_km
    mov %rax, %r9
    mov -16(%rbp), %r10
    imul %r10, %r9
    add %rbx, %r9
    mov -24(%rbp), %r10
    imul %r10, %r9
    mov %rcx, %r10
    sub $1, %r10
    add %r10, %r9
    vmovsd (%r15, %r9, 8), %xmm1
    vsubsd %xmm1, %xmm7, %xmm7
.skip_km:
    
    # Subtract u[i,j,k+1]
    mov %rcx, %r9
    add $1, %r9
    mov -24(%rbp), %r10
    cmp %r9, %r10
    je .skip_kp
    mov %rax, %r10
    mov -16(%rbp), %r9
    imul %r9, %r10
    add %rbx, %r10
    mov -24(%rbp), %r9
    imul %r9, %r10
    mov %rcx, %r9
    add $1, %r9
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
    pop %rcx
    pop %rbx
    ret

.data
.const_6: .double 6.0
