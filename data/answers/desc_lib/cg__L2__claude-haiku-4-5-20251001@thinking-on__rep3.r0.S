.section .rodata
.align 8
.const_six: .double 6.0
.const_one: .double 1.0
.const_zero: .double 0.0

.section .text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments
    mov %rdi, %r12      # nx
    mov %rsi, %r13      # ny
    mov %rdx, %r14      # nz
    mov %rcx, %r15      # iters
    mov %r8, %rbx       # b
    mov %r9, %r10       # x
    mov 56(%rbp), %r11  # work
    
    # Calculate grid_size = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    
    # Work array pointers
    mov %r11, %r8           # r
    lea (%r11,%rax,8), %r9  # p = work + grid_size*8
    lea (%r11,%rax,16), %rcx # Ap = work + grid_size*16
    
    # Special case: iters == 0
    test %r15, %r15
    jz .cg_zero_iters
    
    # === Apply Laplacian to x to compute initial r ===
    # Ap = A*x
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r10, %r8
    mov %rcx, %r9
    call .apply_laplacian
    
    # r = b - A*x (result of Laplacian is in Ap)
    xor %edx, %edx
.init_r_loop:
    cmp %rax, %edx
    jge .init_r_done
    
    movsd (%rbx,%rdx,8), %xmm0
    subsd (%rcx,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rdx,8)
    
    inc %edx
    jmp .init_r_loop
    
.init_r_done:
    # p = r
    xor %edx, %edx
.copy_r_to_p:
    cmp %rax, %edx
    jge .copy_done
    
    movsd (%r8,%rdx,8), %xmm0
    movsd %xmm0, (%r9,%rdx,8)
    
    inc %edx
    jmp .copy_r_to_p
    
.copy_done:
    # === CG iteration loop ===
    xor %r15d, %r15d
    mov 56(%rbp), %r11
    mov 56(%rbp), %rbx
    add $8, %rbx
    imul %rax, %rbx
    add %r11, %rbx
    
    xor %esi, %esi      # iteration counter
    mov 8(%rbp), %r15   # reload iters
    
.cg_loop:
    cmp %r15, %rsi
    jge .cg_done
    
    # Compute p_dot_Ap = p^T * (A*p)
    mov %r12, %rdi
    mov %r13, %rsi_save
    mov %r14, %rdx
    mov %rbx, %r8       # p
    mov %rcx, %r9       # Ap (will contain A*p)
    call .apply_laplacian
    
    # Compute dot products
    xor %edx, %edx
    xorpd %xmm2, %xmm2  # r_dot_r
    xorpd %xmm3, %xmm3  # p_dot_Ap
    
.dot_loop:
    cmp %rax, %edx
    jge .dot_done
    
    movsd (%r8,%rdx,8), %xmm0   # r[i]
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm2          # r_dot_r += r[i]^2
    
    movsd (%rbx,%rdx,8), %xmm0  # p[i]
    movsd (%rcx,%rdx,8), %xmm1  # Ap[i]
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm3          # p_dot_Ap += p[i]*Ap[i]
    
    inc %edx
    jmp .dot_loop
    
.dot_done:
    # alpha = r_dot_r / p_dot_Ap
    movsd %xmm2, %xmm0
    divsd %xmm3, %xmm0          # alpha in xmm0
    
    # x += alpha*p
    # r -= alpha*Ap
    xor %edx, %edx
.update_xr_loop:
    cmp %rax, %edx
    jge .update_xr_done
    
    movsd (%rbx,%rdx,8), %xmm1  # p[i]
    mulsd %xmm0, %xmm1
    addsd (%r10,%rdx,8), %xmm1
    movsd %xmm1, (%r10,%rdx,8)  # x[i] += alpha*p[i]
    
    movsd (%rcx,%rdx,8), %xmm1  # Ap[i]
    mulsd %xmm0, %xmm1
    movsd (%r8,%rdx,8), %xmm2   # r[i]
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r8,%rdx,8)   # r[i] -= alpha*Ap[i]
    
    inc %edx
    jmp .update_xr_loop
    
.update_xr_done:
    # Compute r_new_dot_r_new
    xor %edx, %edx
    xorpd %xmm4, %xmm4
    
.r_new_dot_loop:
    cmp %rax, %edx
    jge .r_new_dot_done
    
    movsd (%r8,%edx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm4
    
    inc %edx
    jmp .r_new_dot_loop
    
.r_new_dot_done:
    # beta = r_new_dot_r_new / r_dot_r
    movsd %xmm4, %xmm1
    divsd %xmm2, %xmm1          # beta in xmm1
    
    # p = r + beta*p
    xor %edx, %edx
.update_p_loop:
    cmp %rax, %edx
    jge .update_p_done
    
    movsd (%rbx,%edx,8), %xmm2  # p[i]
    mulsd %xmm1, %xmm2
    movsd (%r8,%edx,8), %xmm3   # r[i]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx,%edx,8)  # p[i] = r[i] + beta*p[i]
    
    inc %edx
    jmp .update_p_loop
    
.update_p_done:
    inc %esi
    jmp .cg_loop
    
.cg_done:
    # Return r_dot_r
    mov 56(%rbp), %r8
    mov %r8, %rcx
    add $8, %rcx
    imul %rax, %rcx
    add %r8, %rcx
    
    xor %edx, %edx
    xorpd %xmm0, %xmm0
    
.final_dot_loop:
    cmp %rax, %edx
    jge .cg_exit
    
    movsd (%rcx,%rdx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %edx
    jmp .final_dot_loop
    
.cg_zero_iters:
    # Return 0 since no iterations
    xorpd %xmm0, %xmm0
    jmp .cg_exit
    
.cg_exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.apply_laplacian:
    # Apply 7-point Laplacian
    # rdi=nx, rsi=ny, rdx=nz, r8=u, r9=Au
    # (A u)_{ijk} = 6*u_{ijk} - sum of 6 neighbors
    
    xor %r10d, %r10d   # i
.lapl_i_loop:
    cmp %rdi, %r10
    jge .lapl_end
    
    xor %r11d, %r11d   # j
.lapl_j_loop:
    cmp %rsi, %r11
    jge .lapl_i_inc
    
    xor %r12d, %r12d   # k
.lapl_k_loop:
    cmp %rdx, %r12
    jge .lapl_j_inc
    
    # index = (i*ny + j)*nz + k
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rdx, %rax
    add %r12, %rax
    
    # Load center value and multiply by 6
    movsd (%r8,%rax,8), %xmm0
    mulsd .const_six(%rip), %xmm0
    
    # Subtract all 6 neighbors
    # i-1
    cmp $0, %r10
    je .skip_i_minus
    mov %r10, %rbx
    dec %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    subsd (%r8,%rbx,8), %xmm0
.skip_i_minus:
    
    # i+1
    mov %r10, %rbx
    inc %rbx
    cmp %rdi, %rbx
    jge .skip_i_plus
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    subsd (%r8,%rbx,8), %xmm0
.skip_i_plus:
    
    # j-1
    cmp $0, %r11
    je .skip_j_minus
    mov %r10, %rbx
    imul %rsi, %rbx
    mov %r11, %rcx
    dec %rcx
    add %rcx, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    subsd (%r8,%rbx,8), %xmm0
.skip_j_minus:
    
    # j+1
    mov %r11, %rbx
    inc %rbx
    cmp %rsi, %rbx
    jge .skip_j_plus
    mov %r10, %rcx
    imul %rsi, %rcx
    add %rbx, %rcx
    imul %rdx, %rcx
    add %r12, %rcx
    subsd (%r8,%rcx,8), %xmm0
.skip_j_plus:
    
    # k-1
    cmp $0, %r12
    je .skip_k_minus
    mov %r10, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    mov %r12, %rcx
    dec %rcx
    add %rcx, %rbx
    subsd (%r8,%rbx,8), %xmm0
.skip_k_minus:
    
    # k+1
    mov %r12, %rbx
    inc %rbx
    cmp %rdx, %rbx
    jge .skip_k_plus
    mov %r10, %rcx
    imul %rsi, %rcx
    add %r11, %rcx
    imul %rdx, %rcx
    add %rbx, %rcx
    subsd (%r8,%rcx,8), %xmm0
.skip_k_plus:
    
    # Store result
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rdx, %rax
    add %r12, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    inc %r12d
    jmp .lapl_k_loop
    
.lapl_j_inc:
    inc %r11d
    jmp .lapl_j_loop
    
.lapl_i_inc:
    inc %r10d
    jmp .lapl_i_loop
    
.lapl_end:
    ret
