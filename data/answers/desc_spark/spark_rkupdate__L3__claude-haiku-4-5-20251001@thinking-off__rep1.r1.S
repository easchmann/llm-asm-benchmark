.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments
    mov %rdi, %r12              # n
    mov %rsi, %r13              # s0
    mov %rdx, %r14              # s
    mov %rcx, %r15              # flux
    
    # Save XMM arguments to stack
    movsd %xmm0, -8(%rbp)       # dt
    movsd %xmm1, -16(%rbp)      # dx
    movsd %xmm2, -24(%rbp)      # c1
    movsd %xmm3, -32(%rbp)      # c2
    movsd %xmm4, -40(%rbp)      # c3
    movsd %xmm5, -48(%rbp)      # smalldens
    movsd %xmm6, -56(%rbp)      # smalle
    
    # Precompute dt/dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)      # dt/dx
    
    # Precompute c3*dt/dx
    movsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -72(%rbp)      # c3*dt/dx
    
    xor %rbx, %rbx              # i = 0
    
.loop_start:
    cmp %r12, %rbx
    jge .loop_end
    
    # Calculate byte offsets
    mov %rbx, %rax
    imul $48, %rax              # 6 doubles * 8 bytes = 48 bytes per cell
    
    mov %rbx, %r8
    imul $40, %r8               # 5 doubles * 8 bytes = 40 bytes per flux face
    
    # Load s0 values for cell i
    movsd 0(%r13,%rax), %xmm0   # s0[6*i+0] density
    movsd 8(%r13,%rax), %xmm1   # s0[6*i+1] vx
    movsd 16(%r13,%rax), %xmm2  # s0[6*i+2] vy
    movsd 24(%r13,%rax), %xmm3  # s0[6*i+3] vz
    movsd 32(%r13,%rax), %xmm4  # s0[6*i+4] etot
    
    # Save s0 values
    movsd %xmm0, -80(%rbp)      # s0_rho
    movsd %xmm1, -88(%rbp)      # s0_vx
    movsd %xmm2, -96(%rbp)      # s0_vy
    movsd %xmm3, -104(%rbp)     # s0_vz
    movsd %xmm4, -112(%rbp)     # s0_etot
    
    # Load s values for cell i
    movsd 0(%r14,%rax), %xmm0   # s[6*i+0] density
    movsd 8(%r14,%rax), %xmm1   # s[6*i+1] vx
    movsd 16(%r14,%rax), %xmm2  # s[6*i+2] vy
    movsd 24(%r14,%rax), %xmm3  # s[6*i+3] vz
    movsd 32(%r14,%rax), %xmm4  # s[6*i+4] etot
    
    # Save s values
    movsd %xmm0, -120(%rbp)     # s_rho
    movsd %xmm1, -128(%rbp)     # s_vx (stored in extended stack area)
    
    sub $64, %rsp
    movsd %xmm2, 0(%rsp)        # s_vy
    movsd %xmm3, 8(%rsp)        # s_vz
    movsd %xmm4, 16(%rsp)       # s_etot
    
    # Load flux at face i
    movsd 0(%r15,%r8), %xmm5    # flux[5*i+0] mass
    movsd 8(%r15,%r8), %xmm6    # flux[5*i+1] mom_x
    movsd 16(%r15,%r8), %xmm7   # flux[5*i+2] mom_y
    movsd 24(%r15,%r8), %xmm8   # flux[5*i+3] mom_z
    movsd 32(%r15,%r8), %xmm9   # flux[5*i+4] energy
    
    movsd %xmm5, 24(%rsp)       # flux_left[0]
    movsd %xmm6, 32(%rsp)       # flux_left[1]
    movsd %xmm7, 40(%rsp)       # flux_left[2]
    movsd %xmm8, 48(%rsp)       # flux_left[3]
    movsd %xmm9, 56(%rsp)       # flux_left[4]
    
    # Load flux at face i+1
    mov %r8, %r9
    add $40, %r9                # 5*8 bytes to next face
    movsd 0(%r15,%r9), %xmm5    # flux[5*(i+1)+0] mass
    movsd 8(%r15,%r9), %xmm6    # flux[5*(i+1)+1] mom_x
    movsd 16(%r15,%r9), %xmm7   # flux[5*(i+1)+2] mom_y
    movsd 24(%r15,%r9), %xmm8   # flux[5*(i+1)+3] mom_z
    movsd 32(%r15,%r9), %xmm9   # flux[5*(i+1)+4] energy
    
    # Compute density update: c1*s0_rho + c2*s_rho - c3*dt/dx*(flux_right[0] - flux_left[0])
    movsd -24(%rbp), %xmm0      # c1
    movsd -80(%rbp), %xmm1      # s0_rho
    mulsd %xmm1, %xmm0          # c1*s0_rho
    
    movsd -32(%rbp), %xmm1      # c2
    movsd -120(%rbp), %xmm2     # s_rho
    mulsd %xmm2, %xmm1          # c2*s_rho
    addsd %xmm1, %xmm0          # c1*s0_rho + c2*s_rho
    
    movsd -72(%rbp), %xmm1      # c3*dt/dx
    movsd 24(%rsp), %xmm2       # flux_left[0]
    subsd %xmm2, %xmm5          # flux_right[0] - flux_left[0]
    mulsd %xmm1, %xmm5          # c3*dt/dx*(...)
    subsd %xmm5, %xmm0          # new density (conserved)
    
    # Apply minimum
    movsd -48(%rbp), %xmm1      # smalldens
    maxsd %xmm1, %xmm0          # rho_new
    movsd %xmm0, 64(%rsp)       # save rho_new
    
    # Compute mom_x update
    movsd -24(%rbp), %xmm0      # c1
    movsd -80(%rbp), %xmm1      # s0_rho
    movsd -88(%rbp), %xmm2      # s0_vx
    mulsd %xmm2, %xmm1          # s0_rho*s0_vx
    mulsd %xmm1, %xmm0          # c1*s0_rho*s0_vx
    
    movsd -32(%rbp), %xmm1      # c2
    movsd -120(%rbp), %xmm2     # s_rho
    movsd -128(%rbp), %xmm3     # s_vx
    mulsd %xmm3, %xmm2          # s_rho*s_vx
    mulsd %xmm2, %xmm1          # c2*s_rho*s_vx
    addsd %xmm1, %xmm0          # c1*s0_rho*s0_vx + c2*s_rho*s_vx
    
    movsd -72(%rbp), %xmm1      # c3*dt/dx
    movsd 32(%rsp), %xmm2       # flux_left[1]
    movsd 8(%r15,%r9), %xmm3    # flux_right[1]
    subsd %xmm2, %xmm3          # flux_right[1] - flux_left[1]
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, 72(%rsp)       # save mom_x_new
    
    # Compute mom_y update
    movsd -24(%rbp), %xmm0      # c1
    movsd -80(%rbp), %xmm1      # s0_rho
    movsd -96(%rbp), %xmm2      # s0_vy
    mulsd %xmm2, %xmm1          # s0_rho*s0_vy
    mulsd %xmm1, %xmm0          # c1*s0_rho*s0_vy
    
    movsd -32(%rbp), %xmm1      # c2
    movsd -120(%rbp), %xmm2     # s_rho
    movsd 0(%rsp), %xmm3        # s_vy
    mulsd %xmm3, %xmm2          # s_rho*s_vy
    mulsd %xmm2, %xmm1          # c2*s_rho*s_vy
    addsd %xmm1, %xmm0          # c1*s0_rho*s0_vy + c2*s_rho*s_vy
    
    movsd -72(%rbp), %xmm1      # c3*dt/dx
    movsd 40(%rsp), %xmm2       # flux_left[2]
    movsd 16(%r15,%r9), %xmm3   # flux_right[2]
    subsd %xmm2, %xmm3          # flux_right[2] - flux_left[2]
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, 80(%rsp)       # save mom_y_new
    
    # Compute mom_z update
    movsd -24(%rbp), %xmm0      # c1
    movsd -80(%rbp), %xmm1      # s0_rho
    movsd -104(%rbp), %xmm2     # s0_vz
    mulsd %xmm2, %xmm1          # s0_rho*s0_vz
    mulsd %xmm1, %xmm0          # c1*s0_rho*s0_vz
    
    movsd -32(%rbp), %xmm1      # c2
    movsd -120(%rbp), %xmm2     # s_rho
    movsd 8(%rsp), %xmm3        # s_vz
    mulsd %xmm3, %xmm2          # s_rho*s_vz
    mulsd %xmm2, %xmm1          # c2*s_rho*s_vz
    addsd %xmm1, %xmm0          # c1*s0_rho*s0_vz + c2*s_rho*s_vz
    
    movsd -72(%rbp), %xmm1      # c3*dt/dx
    movsd 48(%rsp), %xmm2       # flux_left[3]
    movsd 24(%r15,%r9), %xmm3   # flux_right[3]
    subsd %xmm2, %xmm3          # flux_right[3] - flux_left[3]
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, 88(%rsp)       # save mom_z_new
    
    # Compute etot update (energy conserved)
    movsd -24(%rbp), %xmm0      # c1
    movsd -80(%rbp), %xmm1      # s0_rho
    movsd -112(%rbp), %xmm2     # s0_etot
    mulsd %xmm2, %xmm1          # s0_rho*s0_etot
    mulsd %xmm1, %xmm0          # c1*s0_rho*s0_etot
    
    movsd -32(%rbp), %xmm1      # c2
    movsd -120(%rbp), %xmm2     # s_rho
    movsd 16(%rsp), %xmm3       # s_etot
    mulsd %xmm3, %xmm2          # s_rho*s_etot
    mulsd %xmm2, %xmm1          # c2*s_rho*s_etot
    addsd %xmm1, %xmm0          # c1*s0_rho*s0_etot + c2*s_rho*s_etot
    
    movsd -72(%rbp), %xmm1      # c3*dt/dx
    movsd 56(%rsp), %xmm2       # flux_left[4]
    movsd 32(%r15,%r9), %xmm3   # flux_right[4]
    subsd %xmm2, %xmm3          # flux_right[4] - flux_left[4]
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, 96(%rsp)       # save etot_new (conserved)
    
    # Now convert back to primitive variables
    # rho_new already computed
    movsd 64(%rsp), %xmm0       # rho_new
    
    # vx_new = mom_x_new / rho_new
    movsd 72(%rsp), %xmm1       # mom_x_new
    divsd %xmm0, %xmm1
    movsd %xmm1, 104(%rsp)      # vx_new
    
    # vy_new = mom_y_new / rho_new
    movsd 80(%rsp), %xmm1       # mom_y_new
    divsd %xmm0, %xmm1
    movsd %xmm1, 112(%rsp)      # vy_new
    
    # vz_new = mom_z_new / rho_new
    movsd 88(%rsp), %xmm1       # mom_z_new
    divsd %xmm0, %xmm1
    movsd %xmm1, 120(%rsp)      # vz_new
    
    # etot_new (per mass) = etot_cons_new / rho_new
    movsd 96(%rsp), %xmm1       # etot_cons_new
    divsd %xmm0, %xmm1
    
    # Apply minimum
    movsd -56(%rbp), %xmm2      # smalle
    maxsd %xmm2, %xmm1
    movsd %xmm1, 128(%rsp)      # etot_new
    
    # Compute kinetic energy: 0.5*(vx^2 + vy^2 + vz^2)
    movsd 104(%rsp), %xmm2      # vx_new
    mulsd %xmm2, %xmm2          # vx^2
    movsd 112(%rsp), %xmm3      # vy_new
    mulsd %xmm3, %xmm3          # vy^2
    addsd %xmm3, %xmm2          # vx^2 + vy^2
    movsd 120(%rsp), %xmm3      # vz_new
    mulsd %xmm3, %xmm3          # vz^2
    addsd %xmm3, %xmm2          # vx^2 + vy^2 + vz^2
    
    # Multiply by 0.5 using division by 2.0
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3          # 2.0 * (vx^2 + vy^2 + vz^2)
    movsd %xmm2, %xmm4
    divsd %xmm3, %xmm4          # (vx^2 + vy^2 + vz^2) / 2.0
    
    # eint_new = etot_new - kinetic
    movsd 128(%rsp), %xmm1      # etot_new
    subsd %xmm4, %xmm1
    
    # Apply minimum
    movsd -56(%rbp), %xmm3      # smalle
    maxsd %xmm3, %xmm1
    movsd %xmm1, 136(%rsp)      # eint_new
    
    # Store results in s[6*i + v]
    mov %rbx, %rax
    imul $48, %rax
    
    movsd 64(%rsp), %xmm0       # rho_new
    movsd %xmm0, 0(%r14,%rax)   # s[6*i+0]
    
    movsd 104(%rsp), %xmm0      # vx_new
    movsd %xmm0, 8(%r14,%rax)   # s[6*i+1]
    
    movsd 112(%rsp), %xmm0      # vy_new
    movsd %xmm0, 16(%r14,%rax)  # s[6*i+2]
    
    movsd 120(%rsp), %xmm0      # vz_new
    movsd %xmm0, 24(%r14,%rax)  # s[6*i+3]
    
    movsd 128(%rsp), %xmm0      # etot_new
    movsd %xmm0, 32(%r14,%rax)  # s[6*i+4]
    
    movsd 136(%rsp), %xmm0      # eint_new
    movsd %xmm0, 40(%r14,%rax)  # s[6*i+5]
    
    add $64, %rsp
    inc %rbx
    jmp .loop_start
    
.loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $128, %rsp
    pop %rbp
    ret
