.att_syntax prefix
.globl spark_rkupdate

spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    subq $320, %rsp
    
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
    
    # Save constants
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    movsd %xmm4, -40(%rbp)   # c3
    movsd %xmm5, -48(%rbp)   # smalldens
    movsd %xmm6, -56(%rbp)   # smalle
    
    # Compute r = dt / dx
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   # r
    
    xorq %r8, %r8            # i = 0
    
.loop_i:
    cmpq %rdi, %r8
    jge .done
    
    # Calculate offsets
    movq %r8, %r9
    imulq $6, %r9            # 6*i
    movq %r8, %r10
    imulq $5, %r10           # 5*i
    
    # Load s0[6*i + v]
    movsd (%rsi, %r9), %xmm0
    movsd 8(%rsi, %r9), %xmm1
    movsd 16(%rsi, %r9), %xmm2
    movsd 24(%rsi, %r9), %xmm3
    movsd 32(%rsi, %r9), %xmm4
    
    # Compute u0[]
    movsd %xmm0, (%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 8(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 32(%rsp)
    
    # Load s[6*i + v]
    movsd (%rdx, %r9), %xmm0
    movsd 8(%rdx, %r9), %xmm1
    movsd 16(%rdx, %r9), %xmm2
    movsd 24(%rdx, %r9), %xmm3
    movsd 32(%rdx, %r9), %xmm4
    
    # Compute us[]
    movsd %xmm0, 40(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 48(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 56(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 64(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 72(%rsp)
    
    # Loop over v = 0..4
    xorq %r11, %r11
    
.loop_v:
    cmpq $5, %r11
    jge .end_loop_v
    
    # Load fl[v] and fr[v]
    movq %r10, %rax
    addq %r11, %rax
    movsd (%rcx, %rax, 8), %xmm0     # fl[v]
    
    movq %r10, %rax
    addq $5, %rax
    addq %r11, %rax
    movsd (%rcx, %rax, 8), %xmm1     # fr[v]
    
    # fr[v] - fl[v]
    subsd %xmm0, %xmm1
    
    # Multiply by r
    movsd -64(%rbp), %xmm0
    mulsd %xmm0, %xmm1
    
    # Negate using XOR with sign bit
    movsd .LC_negsign(%rip), %xmm0
    xorpd %xmm0, %xmm1
    
    # u[v] = c1*u0[v] + c2*us[v] + c3*(...negate...)
    movsd -24(%rbp), %xmm0   # c1
    movsd (%rsp, %r11, 8), %xmm2     # u0[v]
    mulsd %xmm2, %xmm0
    
    movsd -32(%rbp), %xmm2   # c2
    movsd 40(%rsp, %r11, 8), %xmm3   # us[v]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd -40(%rbp), %xmm2   # c3
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, 80(%rsp, %r11, 8)
    
    addq $1, %r11
    jmp .loop_v
    
.end_loop_v:
    
    # rho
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
    divsd %xmm0, %xmm1
    movsd %xmm1, 136(%rsp)
    
    # vz = u[3] / rho
    movsd 104(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 144(%rsp)
    
    # e = u[4] / rho
    movsd 112(%rsp), %xmm1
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
    mulsd %xmm0, %xmm0
    
    movsd 136(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    
    movsd 144(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    
    movsd .LC_half(%rip), %xmm2
    mulsd %xmm2, %xmm0
    
    movsd 152(%rsp), %xmm1
    subsd %xmm0, %xmm1
    
    # ei = smalle > ei ? smalle : ei
    movsd -56(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jbe .ei_ok
    movsd %xmm0, %xmm1
.ei_ok:
    
    # Write to s
    movq %r8, %r9
    imulq $6, %r9
    
    movsd 120(%rsp), %xmm0
    movsd %xmm0, (%rdx, %r9)
    
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 8(%rdx, %r9)
    
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 16(%rdx, %r9)
    
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 24(%rdx, %r9)
    
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 32(%rdx, %r9)
    
    movsd %xmm1, 40(%rdx, %r9)
    
    addq $1, %r8
    jmp .loop_i
    
.done:
    leave
    ret

.section .rodata
.LC_half:
    .double 0.5
.LC_negsign:
    .double -0.0
