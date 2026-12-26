.globl spark_rkupdate
.section .text
spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Allocate stack space for local variables (192 bytes)
    subq $192, %rsp
    
    movq %rdi, %r12        # n
    movq %rsi, %r13        # s0
    movq %rdx, %r14        # s
    movq %rcx, %r15        # flux
    
    # Save parameters to stack
    movsd %xmm0, (%rsp)    # dt @ 0
    movsd %xmm1, 8(%rsp)   # dx @ 8
    movsd %xmm2, 16(%rsp)  # c1 @ 16
    movsd %xmm3, 24(%rsp)  # c2 @ 24
    movsd %xmm4, 32(%rsp)  # c3 @ 32
    movsd %xmm5, 40(%rsp)  # smalldens @ 40
    movsd %xmm6, 48(%rsp)  # smalle @ 48
    
    # Compute r = dt / dx
    movsd (%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)  # r @ 56
    
    # Compute 0.5 constant
    movl $1, %eax
    cvtsi2sdl %eax, %xmm0
    movl $2, %eax
    cvtsi2sdl %eax, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)  # half @ 64
    
    xorq %rbx, %rbx        # i = 0
    
main_loop:
    cmpq %r12, %rbx
    jge loop_exit
    
    # Calculate addresses
    movq %rbx, %rax
    imulq $48, %rax        # 6 * 8 = 48 bytes per cell
    leaq (%r13, %rax), %r8 # r8 = &s0[6*i]
    leaq (%r14, %rax), %r9 # r9 = &s[6*i]
    
    movq %rbx, %rax
    imulq $40, %rax        # 5 * 8 = 40 bytes per face
    leaq (%r15, %rax), %r10    # r10 = &flux[5*i]
    leaq 40(%r10), %r11        # r11 = &flux[5*(i+1)]
    
    # Load and compute u0[v] from s0
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 32(%r8), %xmm4
    
    movsd %xmm0, 72(%rsp)     # u0[0] = s0[DENS]
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 80(%rsp)     # u0[1] = s0[DENS]*s0[VELX]
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 88(%rsp)     # u0[2] = s0[DENS]*s0[VELY]
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 96(%rsp)     # u0[3] = s0[DENS]*s0[VELZ]
    movsd %xmm0, %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm7, 104(%rsp)    # u0[4] = s0[DENS]*s0[ENER]
    
    # Load and compute us[v] from s
    movsd (%r9), %xmm0
    movsd 8(%r9), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    movsd 32(%r9), %xmm4
    
    movsd %xmm0, 112(%rsp)    # us[0] = s[DENS]
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 120(%rsp)    # us[1] = s[DENS]*s[VELX]
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 128(%rsp)    # us[2] = s[DENS]*s[VELY]
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 136(%rsp)    # us[3] = s[DENS]*s[VELZ]
    movsd %xmm0, %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm7, 144(%rsp)    # us[4] = s[DENS]*s[ENER]
    
    # Load constants for RK update
    movsd 16(%rsp), %xmm5     # c1
    movsd 24(%rsp), %xmm6     # c2
    movsd 32(%rsp), %xmm7     # c3
    movsd 56(%rsp), %xmm8     # r
    
    # Compute u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v] - fl[v])
    movq $0, %rcx
    
u_loop:
    cmpq $5, %rcx
    jge u_loop_end
    
    movq %rcx, %rax
    imulq $8, %rax
    
    movsd 72(%rsp, %rax), %xmm0    # u0[v]
    mulsd %xmm5, %xmm0             # c1*u0[v]
    movsd 112(%rsp, %rax), %xmm1   # us[v]
    mulsd %xmm6, %xmm1             # c2*us[v]
    addsd %xmm1, %xmm0             # c1*u0[v] + c2*us[v]
    
    movsd (%r10, %rax), %xmm1      # fl[v]
    movsd (%r11, %rax), %xmm2      # fr[v]
    subsd %xmm1, %xmm2             # fr[v] - fl[v]
    mulsd %xmm8, %xmm2             # r*(fr[v] - fl[v])
    mulsd %xmm7, %xmm2             # c3*r*(fr[v] - fl[v])
    subsd %xmm2, %xmm0             # u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v] - fl[v])
    
    movsd %xmm0, 152(%rsp, %rax)
    
    incq %rcx
    jmp u_loop
    
u_loop_end:
    
    # Extract u values
    movsd 152(%rsp), %xmm0   # u[0]
    movsd 160(%rsp), %xmm1   # u[1]
    movsd 168(%rsp), %xmm2   # u[2]
    movsd 176(%rsp), %xmm3   # u[3]
    movsd 184(%rsp), %xmm4   # u[4]
    
    # rho = max(u[0], smalldens)
    movsd 40(%rsp), %xmm9
    comisd %xmm9, %xmm0
    ja rho_keep
    movsd %xmm9, %xmm0
rho_keep:
    
    # Compute velocities and energy by dividing by rho
    movsd %xmm0, %xmm10       # rho
    divsd %xmm10, %xmm1       # vx = u[1]/rho
    divsd %xmm10, %xmm2       # vy = u[2]/rho
    divsd %xmm10, %xmm3       # vz = u[3]/rho
    divsd %xmm10, %xmm4       # e = u[4]/rho
    
    # e = max(e, smalle)
    movsd 48(%rsp), %xmm9
    comisd %xmm9, %xmm4
    ja e_keep
    movsd %xmm9, %xmm4
e_keep:
    
    # Compute kinetic energy: 0.5*(vx^2 + vy^2 + vz^2)
    movsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10       # vx^2
    movsd %xmm2, %xmm11
    mulsd %xmm2, %xmm11       # vy^2
    addsd %xmm11, %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11       # vz^2
    addsd %xmm11, %xmm10      # vx^2 + vy^2 + vz^2
    
    movsd 64(%rsp), %xmm11    # 0.5
    mulsd %xmm11, %xmm10      # kinetic energy = 0.5*(...)
    
    # ei = e - kinetic_energy
    movsd %xmm4, %xmm11
    subsd %xmm10, %xmm11
    
    # ei = max(ei, smalle)
    movsd 48(%rsp), %xmm10
    comisd %xmm10, %xmm11
    ja ei_keep
    movsd %xmm10, %xmm11
ei_keep:
    
    # Store results back to s[6*i]
    movsd %xmm0, (%r9)        # s[DENS] = rho
    movsd %xmm1, 8(%r9)       # s[VELX] = vx
    movsd %xmm2, 16(%r9)      # s[VELY] = vy
    movsd %xmm3, 24(%r9)      # s[VELZ] = vz
    movsd %xmm4, 32(%r9)      # s[ENER] = e
    movsd %xmm11, 40(%r9)     # s[EINT] = ei
    
    incq %rbx
    jmp main_loop
    
loop_exit:
    addq $192, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
