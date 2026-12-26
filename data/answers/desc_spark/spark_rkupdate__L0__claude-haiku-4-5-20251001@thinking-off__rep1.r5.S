.globl spark_rkupdate

spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    subq $160, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle
    
    # Save constants on stack
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    movsd %xmm4, -40(%rbp)   # c3
    movsd %xmm5, -48(%rbp)   # smalldens
    movsd %xmm6, -56(%rbp)   # smalle
    
    # Compute r = dt / dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   # r
    
    xorq %r8, %r8            # i = 0
    
.loop_i:
    cmpq %rdi, %r8
    jge .done
    
    # Calculate offsets: 6*i for state, 5*i for flux
    movq %r8, %r9
    imulq $6, %r9            # r9 = 6*i (count of doubles)
    movq %r8, %r10
    imulq $5, %r10           # r10 = 5*i (count of doubles for flux)
    
    # Load s0[6*i + 0..4]
    leaq (%rsi, %r9, 8), %rax     # address of s0[6*i]
    movsd 0(%rax), %xmm0   # s0[DENS]
    movsd 8(%rax), %xmm1   # s0[VELX]
    movsd 16(%rax), %xmm2  # s0[VELY]
    movsd 24(%rax), %xmm3  # s0[VELZ]
    movsd 32(%rax), %xmm4  # s0[ENER]
    
    # Compute u0[]: density, rho*vx, rho*vy, rho*vz, rho*e
    movsd %xmm0, 0(%rsp)     # u0[0] = density
    movapd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 8(%rsp)     # u0[1] = rho*vx
    movapd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%rsp)    # u0[2] = rho*vy
    movapd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%rsp)    # u0[3] = rho*vz
    movapd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 32(%rsp)    # u0[4] = rho*e
    
    # Load s[6*i + 0..4]
    leaq (%rdx, %r9, 8), %rax     # address of s[6*i]
    movsd 0(%rax), %xmm0   # s[DENS]
    movsd 8(%rax), %xmm1   # s[VELX]
    movsd 16(%rax), %xmm2  # s[VELY]
    movsd 24(%rax), %xmm3  # s[VELZ]
    movsd 32(%rax), %xmm4  # s[ENER]
    
    # Compute us[]: density, rho*vx, rho*vy, rho*vz, rho*e
    movsd %xmm0, 40(%rsp)    # us[0] = density
    movapd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 48(%rsp)    # us[1] = rho*vx
    movapd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 56(%rsp)    # us[2] = rho*vy
    movapd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 64(%rsp)    # us[3] = rho*vz
    movapd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 72(%rsp)    # us[4] = rho*e
    
    # Loop over v = 0..4
    xorq %r11, %r11
    
.loop_v:
    cmpq $5, %r11
    jge .end_loop_v
    
    # Load fl[v] from flux[5*i + v]
    leaq (%rcx, %r10, 8), %rax     # address of flux[5*i]
    movsd (%rax, %r11, 8), %xmm0   # fl[v]
    
    # Load fr[v] from flux[5*(i+1) + v]
    movq %r10, %rax
    addq $5, %rax                  # 5*(i+1)
    leaq (%rcx, %rax, 8), %rax     # address of flux[5*(i+1)]
    movsd (%rax, %r11, 8), %xmm1   # fr[v]
    
    # Compute flux difference: fr[v] - fl[v]
    subsd %xmm0, %xmm1
    
    # Multiply by -r: -r * (fr[v] - fl[v])
    movsd -64(%rbp), %xmm0   # r
    mulsd %xmm0, %xmm1
    # Negate
    movsd .LC_negone(%rip), %xmm0
    mulsd %xmm0, %xmm1
    
    # u[v] = c1*u0[v] + c2*us[v] + c3*(-r*(fr[v]-fl[v]))
    movsd -24(%rbp), %xmm0   # c1
    movsd 0(%rsp, %r11, 8), %xmm2   # u0[v]
    mulsd %xmm2, %xmm0
    
    movsd -32(%rbp), %xmm2   # c2
    movsd 40(%rsp, %r11, 8), %xmm3  # us[v]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd -40(%rbp), %xmm2   # c3
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, 80(%rsp, %r11, 8)  # u[v]
    
    addq $1, %r11
    jmp .loop_v
    
.end_loop_v:
    
    # rho = u[0] > smalldens ? u[0] : smalldens
    movsd 80(%rsp), %xmm0
    movsd -48(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .rho_ok
    movsd %xmm1, %xmm0
.rho_ok:
    movsd %xmm0, 120(%rsp)
    
    # vx = u[1] / rho
    movsd 88(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 128(%rsp)
    
    # vy = u[2] / rho
    movsd 96(%rsp), %xmm1
    movsd 120(%rsp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 136(%rsp)
    
    # vz = u[3] / rho
    movsd 104(%rsp), %xmm1
    movsd 120(%rsp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 144(%rsp)
    
    # e = u[4] / rho
    movsd 112(%rsp), %xmm1
    movsd 120(%rsp), %xmm0
    divsd %xmm0, %xmm1
    
    # e = smalle > e ? smalle : e
    movsd -56(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jbe .e_ok
    movsd %xmm0, %xmm1
.e_ok:
    movsd %xmm1, 152(%rsp)
    
    # ei = e - 0.5 * (vx*vx + vy*vy + vz*vz)
    movsd 128(%rsp), %xmm0
    mulsd %xmm0, %xmm0      # vx*vx
    
    movsd 136(%rsp), %xmm1
    mulsd %xmm1, %xmm1      # vy*vy
    addsd %xmm1, %xmm0
    
    movsd 144(%rsp), %xmm1
    mulsd %xmm1, %xmm1      # vz*vz
    addsd %xmm1, %xmm0
    
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0      # 0.5 * (vx*vx + vy*vy + vz*vz)
    
    movsd 152(%rsp), %xmm1
    subsd %xmm0, %xmm1      # e - 0.5*...
    
    # ei = smalle > ei ? smalle : ei
    movsd -56(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jbe .ei_ok
    movsd %xmm0, %xmm1
.ei_ok:
    
    # Write to s[6*i + 0..5]
    movq %r8, %r9
    imulq $6, %r9
    leaq (%rdx, %r9, 8), %rax
    
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 0(%rax)
    
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 8(%rax)
    
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 16(%rax)
    
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 24(%rax)
    
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 32(%rax)
    
    movsd %xmm1, 40(%rax)
    
    addq $1, %r8
    jmp .loop_i
    
.done:
    leave
    ret

.section .rodata
.align 8
.LC_half:
    .double 0.5
.LC_negone:
    .double -1.0
