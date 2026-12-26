.globl spark_rkupdate
.p2align 4
spark_rkupdate:
    # Arguments (System V calling convention):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # [rsp+8] = c3
    # [rsp+16] = smalldens
    # [rsp+24] = smalle
    
    push %rbx
    push %r12
    push %r13
    
    # Calculate r = dt / dx
    movsd %xmm0, %xmm4
    divsd %xmm1, %xmm4      # xmm4 = r = dt / dx
    
    # Load c3, smalldens, smalle from stack
    movsd 32(%rsp), %xmm5   # xmm5 = c3
    movsd 40(%rsp), %xmm6   # xmm6 = smalldens
    movsd 48(%rsp), %xmm7   # xmm7 = smalle
    
    test %rdi, %rdi
    jz .Lexit
    
    xor %r8, %r8            # i = 0
    
.Lloop:
    cmp %r8, %rdi
    jle .Lexit
    
    # Calculate addresses
    # a = s0 + 6*i
    mov %r8, %r9
    imul $48, %r9           # r9 = 6*i*8 = 48*i
    mov %rsi, %r10
    add %r9, %r10           # r10 = a
    
    # b = s + 6*i
    mov %rdx, %r11
    add %r9, %r11           # r11 = b
    
    # fl = flux + 5*i
    mov %r8, %r12
    imul $40, %r12          # r12 = 5*i*8 = 40*i
    mov %rcx, %r13
    add %r12, %r13          # r13 = fl
    
    # fr = flux + 5*(i+1)
    mov %r12, %rax
    add $40, %rax           # rax = 5*(i+1)*8
    add %rcx, %rax          # rax = fr
    
    # Allocate local stack space for u0[5], us[5], u[5]
    sub $120, %rsp          # 5*8*3 = 120 bytes
    
    # Build u0 array: { a[DENS], a[DENS]*a[VELX], a[DENS]*a[VELY], a[DENS]*a[VELZ], a[DENS]*a[ENER] }
    movsd 0(%r10), %xmm8    # a[DENS]
    movsd %xmm8, 0(%rsp)    # u0[0] = a[DENS]
    
    movsd 8(%r10), %xmm9    # a[VELX]
    mulsd %xmm8, %xmm9
    movsd %xmm9, 8(%rsp)    # u0[1] = a[DENS]*a[VELX]
    
    movsd 16(%r10), %xmm9   # a[VELY]
    mulsd %xmm8, %xmm9
    movsd %xmm9, 16(%rsp)   # u0[2] = a[DENS]*a[VELY]
    
    movsd 24(%r10), %xmm9   # a[VELZ]
    mulsd %xmm8, %xmm9
    movsd %xmm9, 24(%rsp)   # u0[3] = a[DENS]*a[VELZ]
    
    movsd 32(%r10), %xmm9   # a[ENER]
    mulsd %xmm8, %xmm9
    movsd %xmm9, 32(%rsp)   # u0[4] = a[DENS]*a[ENER]
    
    # Build us array: { b[DENS], b[DENS]*b[VELX], b[DENS]*b[VELY], b[DENS]*b[VELZ], b[DENS]*b[ENER] }
    movsd 0(%r11), %xmm8    # b[DENS]
    movsd %xmm8, 40(%rsp)   # us[0] = b[DENS]
    
    movsd 8(%r11), %xmm9    # b[VELX]
    mulsd %xmm8, %xmm9
    movsd %xmm9, 48(%rsp)   # us[1] = b[DENS]*b[VELX]
    
    movsd 16(%r11), %xmm9   # b[VELY]
    mulsd %xmm8, %xmm9
    movsd %xmm9, 56(%rsp)   # us[2] = b[DENS]*b[VELY]
    
    movsd 24(%r11), %xmm9   # b[VELZ]
    mulsd %xmm8, %xmm9
    movsd %xmm9, 64(%rsp)   # us[3] = b[DENS]*b[VELZ]
    
    movsd 32(%r11), %xmm9   # b[ENER]
    mulsd %xmm8, %xmm9
    movsd %xmm9, 72(%rsp)   # us[4] = b[DENS]*b[ENER]
    
    # Compute u[v] = c1 * u0[v] + c2 * us[v] + c3 * -(r * (fr[v] - fl[v]))
    # for v = 0..4
    
    xor %rbx, %rbx          # v = 0
    
.Lcomp_u:
    cmp $5, %rbx
    jge .Lend_comp_u
    
    # fl[v]
    movsd (%r13, %rbx, 8), %xmm8
    
    # fr[v]
    movsd (%rax, %rbx, 8), %xmm9
    
    # fr[v] - fl[v]
    subsd %xmm8, %xmm9
    
    # r * (fr[v] - fl[v])
    mulsd %xmm4, %xmm9
    
    # -(r * (fr[v] - fl[v])) by multiplying by -1.0
    movsd .Lneg_one(%rip), %xmm14
    mulsd %xmm14, %xmm9
    
    # c3 * -(r * (fr[v] - fl[v]))
    mulsd %xmm5, %xmm9
    
    # c1 * u0[v]
    movsd (%rsp, %rbx, 8), %xmm10
    mulsd %xmm2, %xmm10
    
    # c2 * us[v]
    movsd 40(%rsp, %rbx, 8), %xmm11
    mulsd %xmm3, %xmm11
    
    # c1 * u0[v] + c2 * us[v]
    addsd %xmm11, %xmm10
    
    # c1 * u0[v] + c2 * us[v] + c3 * -(r * (fr[v] - fl[v]))
    addsd %xmm9, %xmm10
    
    # Store u[v]
    movsd %xmm10, 80(%rsp, %rbx, 8)
    
    inc %rbx
    jmp .Lcomp_u
    
.Lend_comp_u:
    # Extract u values
    movsd 80(%rsp), %xmm8   # u[0] = rho_raw
    movsd 88(%rsp), %xmm9   # u[1] = rho*vx
    movsd 96(%rsp), %xmm10  # u[2] = rho*vy
    movsd 104(%rsp), %xmm11 # u[3] = rho*vz
    movsd 112(%rsp), %xmm12 # u[4] = rho*e
    
    # rho = u[0] > smalldens ? u[0] : smalldens
    movsd %xmm8, %xmm0
    comisd %xmm6, %xmm0
    jg .Lrho_ok
    movsd %xmm6, %xmm0      # rho = smalldens
.Lrho_ok:
    
    # vx = u[1] / rho
    movsd %xmm9, %xmm1
    divsd %xmm0, %xmm1
    
    # vy = u[2] / rho
    movsd %xmm10, %xmm2
    divsd %xmm0, %xmm2
    
    # vz = u[3] / rho
    movsd %xmm11, %xmm3
    divsd %xmm0, %xmm3
    
    # e = u[4] / rho
    movsd %xmm12, %xmm4
    divsd %xmm0, %xmm4
    
    # e = smalle > e ? smalle : e
    comisd %xmm4, %xmm7
    jbe .Le_ok
    movsd %xmm7, %xmm4      # e = smalle
.Le_ok:
    
    # ei = e - 0.5 * (vx*vx + vy*vy + vz*vz)
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8      # vx*vx
    
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9      # vy*vy
    addsd %xmm9, %xmm8
    
    movsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9      # vz*vz
    addsd %xmm9, %xmm8
    
    movsd .Lhalf(%rip), %xmm9
    mulsd %xmm9, %xmm8      # 0.5 * (vx*vx + vy*vy + vz*vz)
    
    movsd %xmm4, %xmm5
    subsd %xmm8, %xmm5      # ei = e - 0.5*(vx*vx + vy*vy + vz*vz)
    
    # ei = smalle > ei ? smalle : ei
    comisd %xmm5, %xmm7
    jbe .Lei_ok
    movsd %xmm7, %xmm5      # ei = smalle
.Lei_ok:
    
    # Store results in s
    movsd %xmm0, 0(%r11)    # b[DENS] = rho
    movsd %xmm1, 8(%r11)    # b[VELX] = vx
    movsd %xmm2, 16(%r11)   # b[VELY] = vy
    movsd %xmm3, 24(%r11)   # b[VELZ] = vz
    movsd %xmm4, 32(%r11)   # b[ENER] = e
    movsd %xmm5, 40(%r11)   # b[EINT] = ei
    
    # Clean up stack
    add $120, %rsp
    
    # Next iteration
    inc %r8
    jmp .Lloop
    
.Lexit:
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.p2align 3
.Lhalf:
    .double 0.5
.Lneg_one:
    .double -1.0
