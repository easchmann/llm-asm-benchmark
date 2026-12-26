.text
.globl cg

cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp
    
    # Local storage (relative to rbp):
    # -8: nx, -16: ny, -24: nz, -32: iters
    # -40: b, -48: x, -56: work
    # -64: grid_size, -72: ny*nz (stride for i)
    # -80: rrr (residual norm squared)
    
    movq %rdi, -8(%rbp)       # nx
    movq %rsi, -16(%rbp)      # ny
    movq %rdx, -24(%rbp)      # nz
    movq %rcx, -32(%rbp)      # iters
    movq %r8, -40(%rbp)       # b
    movq %r9, -48(%rbp)       # x
    movq 16(%rbp), %r8        # work (7th argument)
    movq %r8, -56(%rbp)
    
    # Calculate grid_size = nx * ny * nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, -64(%rbp)
    
    # Calculate ny*nz (stride in i dimension)
    movq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, -72(%rbp)
    
    # === Step 1: Compute r = b - A*x ===
    # Apply Laplacian to x, store in Ap = work[2*n..3*n-1]
    xorq %r12, %r12           # loop index
    movq -64(%rbp), %r13      # grid_size
    movq -48(%rbp), %r9       # x pointer
    movq -56(%rbp), %r10      # work pointer
    
.apply_lap_x_loop:
    cmpq %r13, %r12
    jge .apply_lap_x_done
    
    # Compute (i,j,k) from linear index r12
    movq %r12, %rax
    xorq %rdx, %rdx
    movq -24(%rbp), %rcx      # nz
    divq %rcx                 # rax=i*ny+j, rdx=k
    movq %rdx, %r14           # r14 = k
    movq %rax, %rbx
    xorq %rdx, %rdx
    movq -16(%rbp), %rcx      # ny
    divq %rcx                 # rax=i, rdx=j
    movq %rdx, %r15           # r15 = j
    movq %rax, %r8            # r8 = i
    
    # Load x[r12]
    movsd (%r9,%r12,8), %xmm0
    
    # Result = 6*x[r12]
    movsd %xmm0, %xmm1
    mulsd .const_6(%rip), %xmm1
    
    # Subtract x[i-1,j,k] if i > 0
    testq %r8, %r8
    jz .skip_xim1
    movq %r12, %rcx
    subq -72(%rbp), %rcx      # subtract ny*nz
    subsd (%r9,%rcx,8), %xmm1
.skip_xim1:
    
    # Subtract x[i+1,j,k] if i < nx-1
    movq %r8, %rcx
    incq %rcx
    cmpq -8(%rbp), %rcx
    jge .skip_xip1
    movq %r12, %rcx
    addq -72(%rbp), %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xip1:
    
    # Subtract x[i,j-1,k] if j > 0
    testq %r15, %r15
    jz .skip_xjm1
    movq %r12, %rcx
    subq -24(%rbp), %rcx      # subtract nz
    subsd (%r9,%rcx,8), %xmm1
.skip_xjm1:
    
    # Subtract x[i,j+1,k] if j < ny-1
    movq %r15, %rcx
    incq %rcx
    cmpq -16(%rbp), %rcx
    jge .skip_xjp1
    movq %r12, %rcx
    addq -24(%rbp), %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xjp1:
    
    # Subtract x[i,j,k-1] if k > 0
    testq %r14, %r14
    jz .skip_xkm1
    movq %r12, %rcx
    decq %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xkm1:
    
    # Subtract x[i,j,k+1] if k < nz-1
    movq %r14, %rcx
    incq %rcx
    cmpq -24(%rbp), %rcx
    jge .skip_xkp1
    movq %r12, %rcx
    incq %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xkp1:
    
    # Store A*x in Ap = work + 2*grid_size
    movq %r10, %rax
    movq -64(%rbp), %rcx
    leaq (%rax,%rcx,8), %rax
    leaq (%rax,%rcx,8), %rax
    movsd %xmm1, (%rax,%r12,8)
    
    incq %r12
    jmp .apply_lap_x_loop
    
.apply_lap_x_done:
    # Compute r = b - A*x
    movq -40(%rbp), %r11      # b
    movq -56(%rbp), %r10      # work (r array)
    movq -64(%rbp), %r12      # grid_size
    movq %r10, %rax
    movq %r12, %rcx
    leaq (%rax,%rcx,8), %rax
    leaq (%rax,%rcx,8), %r8   # Ap
    
    xorq %r13, %r13
.compute_r_loop:
    cmpq %r12, %r13
    jge .compute_r_done
    movsd (%r11,%r13,8), %xmm0
    subsd (%r8,%r13,8), %xmm0
    movsd %xmm0, (%r10,%r13,8)
    incq %r13
    jmp .compute_r_loop
    
.compute_r_done:
    # Copy r to p
    movq -56(%rbp), %r10
    movq -64(%rbp), %r12
    leaq (%r10,%r12,8), %r11  # p
    xorq %r13, %r13
.copy_p_loop:
    cmpq %r12, %r13
    jge .copy_p_done
    movsd (%r10,%r13,8), %xmm0
    movsd %xmm0, (%r11,%r13,8)
    incq %r13
    jmp .copy_p_loop
    
.copy_p_done:
    # Compute rrr = r^T * r
    xorpd %xmm0, %xmm0
    xorq %r13, %r13
.dot_r_loop:
    cmpq %r12, %r13
    jge .dot_r_done
    movsd (%r10,%r13,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    jmp .dot_r_loop
    
.dot_r_done:
    movsd %xmm0, -80(%rbp)
    
    # Check if iters == 0
    movq -32(%rbp), %rcx
    testq %rcx, %rcx
    jz .cg_main_done
    
    # === Main CG loop ===
    xorq %r14, %r14           # m = 0
    
.cg_main_loop:
    cmpq %rcx, %r14
    jge .cg_main_done
    
    movq -56(%rbp), %r10      # work
    movq -64(%rbp), %r12      # grid_size
    leaq (%r10,%r12,8), %r11  # p
    
    # Apply Laplacian to p
    xorq %rbx, %rbx
.apply_lap_p_loop:
    cmpq %r12, %rbx
    jge .apply_lap_p_done
    
    movq %rbx, %rax
    xorq %rdx, %rdx
    movq -24(%rbp), %rcx
    divq %rcx
    movq %rdx, %r14
    movq %rax, %rax
    xorq %rdx, %rdx
    movq -16(%rbp), %rcx
    divq %rcx
    movq %rdx, %r15
    movq %rax, %r8
    
    movsd (%r11,%rbx,8), %xmm0
    movsd %xmm0, %xmm1
    mulsd .const_6(%rip), %xmm1
    
    testq %r8, %r8
    jz .skip_pim1
    movq %rbx, %rcx
    subq -72(%rbp), %rcx
    subsd (%r11,%rcx,8), %xmm1
.skip_pim1:
    movq %r8, %rcx
    incq %rcx
    cmpq -8(%rbp), %rcx
    jge .skip_pip1
    movq %rbx, %rcx
    addq -72(%rbp), %rcx
    subsd (%r11,%rcx,8), %xmm1
.skip_pip1:
    testq %r15, %r15
    jz .skip_pjm1
    movq %rbx, %rcx
    subq -24(%rbp), %rcx
    subsd (%r11,%rcx,8), %xmm1
.skip_pjm1:
    movq %r15, %rcx
    incq %rcx
    cmpq -16(%rbp), %rcx
    jge .skip_pjp1
    movq %rbx, %rcx
    addq -24(%rbp), %rcx
    subsd (%r11,%rcx,8), %xmm1
.skip_pjp1:
    testq %r14, %r14
    jz .skip_pkm1
    movq %rbx, %rcx
    decq %rcx
    subsd (%r11,%rcx,8), %xmm1
.skip_pkm1:
    movq %r14, %rcx
    incq %rcx
    cmpq -24(%rbp), %rcx
    jge .skip_pkp1
    movq %rbx, %rcx
    incq %rcx
    subsd (%r11,%rcx,8), %xmm1
.skip_pkp1:
    
    movq %r10, %rax
    movq -64(%rbp), %rcx
    leaq (%rax,%rcx,8), %rax
    leaq (%rax,%rcx,8), %rax
    movsd %xmm1, (%rax,%rbx,8)
    
    incq %rbx
    jmp .apply_lap_p_loop
    
.apply_lap_p_done:
    # Compute p^T * Ap
    movq -56(%rbp), %r10
    movq -64(%rbp), %r12
    leaq (%r10,%r12,8), %r11
    movq %r10, %rax
    movq %r12, %rcx
    leaq (%rax,%rcx,8), %rax
    leaq (%rax,%rcx,8), %r15
    
    xorpd %xmm2, %xmm2
    xorq %rbx, %rbx
.pap_loop:
    cmpq %r12, %rbx
    jge .pap_done
    movsd (%r11,%rbx,8), %xmm0
    movsd (%r15,%rbx,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    incq %rbx
    jmp .pap_loop
    
.pap_done:
    # alpha = rrr / pAp
    movsd -80(%rbp), %xmm0
    divsd %xmm2, %xmm0
    
    # x += alpha * p
    movq -48(%rbp), %r9
    xorq %rbx, %rbx
.update_x_loop:
    cmpq %r12, %rbx
    jge .update_x_done
    movsd (%r11,%rbx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r9,%rbx,8), %xmm1
    movsd %xmm1, (%r9,%rbx,8)
    incq %rbx
    jmp .update_x_loop
    
.update_x_done:
    # r -= alpha * Ap
    xorq %rbx, %rbx
.update_r_loop:
    cmpq %r12, %rbx
    jge .update_r_done
    movsd (%r15,%rbx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r10,%rbx,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r10,%rbx,8)
    incq %rbx
    jmp .update_r_loop
    
.update_r_done:
    # rrr_new = r^T * r
    xorpd %xmm3, %xmm3
    xorq %rbx, %rbx
.rrr_new_loop:
    cmpq %r12, %rbx
    jge .rrr_new_done
    movsd (%r10,%rbx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    incq %rbx
    jmp .rrr_new_loop
    
.rrr_new_done:
    # beta = rrr_new / rrr
    movsd -80(%rbp), %xmm4
    movsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    
    # p = r + beta * p
    xorq %rbx, %rbx
.update_p_loop:
    cmpq %r12, %rbx
    jge .update_p_done
    movsd (%r11,%rbx,8), %xmm1
    mulsd %xmm5, %xmm1
    addsd (%r10,%rbx,8), %xmm1
    movsd %xmm1, (%r11,%rbx,8)
    incq %rbx
    jmp .update_p_loop
    
.update_p_done:
    # rrr = rrr_new
    movsd %xmm3, -80(%rbp)
    
    movq -32(%rbp), %rcx
    incq %r14
    jmp .cg_main_loop
    
.cg_main_done:
    movsd -80(%rbp), %xmm0
    
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.const_6:
    .double 6.0
