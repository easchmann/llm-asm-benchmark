.section .rodata
.align 8
.LC0: .double 0.5

.text
.globl spark_rkupdate

spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    subq $160, %rsp
    
    # Save floating point arguments
    movsd %xmm0, -8(%rbp)         # dt
    movsd %xmm1, -16(%rbp)        # dx
    movsd %xmm2, -24(%rbp)        # c1
    movsd %xmm3, -32(%rbp)        # c2
    movsd %xmm4, -40(%rbp)        # c3
    movsd %xmm5, -48(%rbp)        # smalldens
    movsd %xmm6, -56(%rbp)        # smalle
    
    # Save integer arguments in rsp-relative offsets
    movq %rdi, 0(%rsp)            # n
    movq %rsi, 8(%rsp)            # s0
    movq %rdx, 16(%rsp)           # s
    movq %rcx, 24(%rsp)           # flux
    
    xorq %r8, %r8                 # i = 0 (loop counter)
    
.loop_cells:
    movq 0(%rsp), %rax            # rax = n
    cmpq %rax, %r8                # compare i with n
    jge .end_loop                 # jump if i >= n
    
    # Calculate indices: r9 = 6*i, r10 = 5*i
    movq %r8, %r9
    imulq $6, %r9
    movq %r8, %r10
    imulq $5, %r10
    
    # Load s0[6*i + 0..4]
    movq 8(%rsp), %rax
    movsd (%rax,%r9,8), %xmm5     # rho0
    movsd 8(%rax,%r9,8), %xmm6    # vx0
    movsd 16(%rax,%r9,8), %xmm7   # vy0
    movsd 24(%rax,%r9,8), %xmm8   # vz0
    movsd 32(%rax,%r9,8), %xmm9   # E0
    
    # Load s[6*i + 0..4]
    movq 16(%rsp), %rax
    movsd (%rax,%r9,8), %xmm10    # rho
    movsd 8(%rax,%r9,8), %xmm11   # vx
    movsd 16(%rax,%r9,8), %xmm12  # vy
    movsd 24(%rax,%r9,8), %xmm13  # vz
    movsd 32(%rax,%r9,8), %xmm14  # E
    
    # Compute conserved U0[0..4] at [rsp+32..72]
    movsd %xmm5, 32(%rsp)         # U0[0] = rho0
    movsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, 40(%rsp)         # U0[1] = rho0*vx0
    movsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 48(%rsp)         # U0[2] = rho0*vy0
    movsd %xmm5, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, 56(%rsp)         # U0[3] = rho0*vz0
    movsd %xmm5, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 64(%rsp)         # U0[4] = rho0*E0
    
    # Compute conserved Us[0..4] at [rsp+72..112]
    movsd %xmm10, 72(%rsp)        # Us[0] = rho
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 80(%rsp)         # Us[1] = rho*vx
    movsd %xmm10, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, 88(%rsp)         # Us[2] = rho*vy
    movsd %xmm10, %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 96(%rsp)         # Us[3] = rho*vz
    movsd %xmm10, %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, 104(%rsp)        # Us[4] = rho*E
    
    # Precompute dt/dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, %xmm15           # save in xmm15
    
    # Compute W[0..4] at [rsp+112..152]
    xorq %r11, %r11               # k = 0
    
.loop_components:
    cmpq $5, %r11
    jge .end_components
    
    # Load U0[k], Us[k]
    movsd 32(%rsp,%r11,8), %xmm0  # U0[k]
    movsd 72(%rsp,%r11,8), %xmm1  # Us[k]
    
    # Load flux values
    movq 24(%rsp), %rax
    movq %r10, %rbx
    addq %r11, %rbx
    movsd (%rax,%rbx,8), %xmm2    # flux[5*i+k]
    
    movq 24(%rsp), %rax
    movq %r10, %rbx
    addq $5, %rbx
    addq %r11, %rbx
    movsd (%rax,%rbx,8), %xmm3    # flux[5*(i+1)+k]
    
    subsd %xmm2, %xmm3            # flux_diff
    
    # W[k] = c1*U0[k] + c2*Us[k] - c3*(dt/dx)*flux_diff
    movsd -24(%rbp), %xmm4        # c1
    mulsd %xmm0, %xmm4
    
    movsd -32(%rbp), %xmm5        # c2
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    
    movsd -40(%rbp), %xmm5        # c3
    mulsd %xmm15, %xmm5           # c3 * (dt/dx)
    mulsd %xmm3, %xmm5            # * flux_diff
    subsd %xmm5, %xmm4
    
    movsd %xmm4, 112(%rsp,%r11,8)
    
    incq %r11
    jmp .loop_components
    
.end_components:
    # rho' = max(W[0], smalldens)
    movsd 112(%rsp), %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm15           # save rho'
    
    # vx' = W[1] / rho'
    movsd 120(%rsp), %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, %xmm11           # save vx'
    
    # vy' = W[2] / rho'
    movsd 128(%rsp), %xmm1
    divsd %xmm15, %xmm1
    movsd %xmm1, %xmm12           # save vy'
    
    # vz' = W[3] / rho'
    movsd 136(%rsp), %xmm2
    divsd %xmm15, %xmm2
    movsd %xmm2, %xmm13           # save vz'
    
    # E' = max(W[4]/rho', smalle)
    movsd 144(%rsp), %xmm3
    divsd %xmm15, %xmm3
    movsd -56(%rbp), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm3, %xmm14           # save E'
    
    # KE = 0.5 * (vx'^2 + vy'^2 + vz'^2)
    movsd %xmm11, %xmm4
    mulsd %xmm4, %xmm4
    movsd %xmm12, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm13, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd .LC0(%rip), %xmm5
    mulsd %xmm5, %xmm4
    
    # e' = max(E' - KE, smalle)
    movsd %xmm14, %xmm5
    subsd %xmm4, %xmm5
    movsd -56(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, %xmm10           # save e'
    
    # Store results back to s[6*i + 0..5]
    movq %r8, %r9
    imulq $6, %r9
    movq 16(%rsp), %rax
    
    movsd %xmm15, (%rax,%r9,8)
    movsd %xmm11, 8(%rax,%r9,8)
    movsd %xmm12, 16(%rax,%r9,8)
    movsd %xmm13, 24(%rax,%r9,8)
    movsd %xmm14, 32(%rax,%r9,8)
    movsd %xmm10, 40(%rax,%r9,8)
    
    incq %r8
    jmp .loop_cells
    
.end_loop:
    addq $160, %rsp
    popq %rbx
    popq %rbp
    ret
