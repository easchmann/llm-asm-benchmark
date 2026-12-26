.globl spark_rkupdate
.p2align 4
spark_rkupdate:
    # Arguments (System V calling convention):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # r8 = (not used in first 6)
    # r9 = (not used in first 6)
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
    sub $8, %rsp            # Align stack to 16 bytes for internal calls
    
    # Load arguments from stack (adjusted for pushes)
    movsd 32(%rsp), %xmm4   # xmm4 = c3
    movsd 40(%rsp), %xmm5   # xmm5 = smalldens
    movsd 48(%rsp), %xmm6   # xmm6 = smalle
    
    # Calculate r = dt / dx
    divsd %xmm1, %xmm0      # xmm0 = r = dt / dx
    
    test %rdi, %rdi
    jz .Lexit
    
    xor %r8, %r8            # i = 0
    
.Lloop:
    cmp %r8, %rdi
    jle .Lexit
    
    # Calculate addresses
    # a = s0 + 6*i*8
    mov %r8, %r9
    imul $48, %r9           # r9 = 48*i
    mov %rsi, %r10
    add %r9, %r10           # r10 = a
    
    # b = s + 6*i*8
    mov %rdx, %r11
    add %r9, %r11           # r11 = b
    
    # fl = flux + 5*i*8
    mov %r8, %r12
    imul $40, %r12          # r12 = 40*i
    mov %rcx, %r13
    add %r12, %r13          # r13 = fl
    
    # fr = flux + 5*(i+1)*8
    lea 40(%r12, %rcx), %rax # rax = fr
    
    # Allocate local stack space for u0[5], us[5], u[5]
    sub $120, %rsp          # 5*8*3 = 120 bytes
    
    # Build u0 array: { a[DENS], a[DENS]*a[VELX], a[DENS]*a[VELY], a[DENS]*a[VELZ], a[DENS]*a[ENER] }
    movsd 0(%r10), %xmm7    # a[DENS]
    movsd %xmm7, 0(%rsp)    # u0[0] = a[DENS]
    
    movsd 8(%r10), %xmm8    # a[VELX]
    mulsd %xmm7, %xmm8
    movsd %xmm8, 8(%rsp)    # u0[1]
    
    movsd 16(%r10), %xmm8   # a[VELY]
    mulsd %xmm7, %xmm8
    movsd %xmm8, 16(%rsp)   # u0[2]
    
    movsd 24(%r10), %xmm8   # a[VELZ]
    mulsd %xmm7, %xmm8
    movsd %xmm8, 24(%rsp)   # u0[3]
    
    movsd 32(%r10), %xmm8   # a[ENER]
    mulsd %xmm7, %xmm8
    movsd %xmm8, 32(%rsp)   # u0[4]
    
    # Build us array: { b[DENS], b[DENS]*b[VELX], b[DENS]*b[VELY], b[DENS]*b[VELZ], b[DENS]*b[ENER] }
    movsd 0(%r11), %xmm7    # b[DENS]
    movsd %xmm7, 40(%rsp)   # us[0]
    
    movsd 8(%r11), %xmm8    # b[VELX]
    mulsd %xmm7, %xmm8
    movsd %xmm8, 48(%rsp)   # us[1]
    
    movsd 16(%r11), %xmm8   # b[VELY]
    mulsd %xmm7, %xmm8
    movsd %xmm8, 56(%rsp)   # us[2]
    
    movsd 24(%r11), %xmm8   # b[VELZ]
    mulsd %xmm7, %xmm8
    movsd %xmm8, 64(%rsp)   # us[3]
    
    movsd 32(%r11), %xmm8   # b[ENER]
    mulsd %xmm7, %xmm8
    movsd %xmm8, 72(%rsp)   # us[4]
    
    # Compute u[v] = c1 * u0[v] + c2 * us[v] + c3 * -(r * (fr[v] - fl[v]))
    xor %rbx, %rbx          # v = 0
    
.Lcomp_u:
    cmp $5, %rbx
    jge .Lend_comp_u
    
    # Load u0[v], us[v]
    movsd (%rsp, %rbx, 8), %xmm7    # u0[v]
    movsd 40(%rsp, %rbx, 8), %xmm8  # us[v]
    
    # Load fl[v], fr[v]
    movsd (%r13, %rbx, 8), %xmm9    # fl[v]
    movsd (%rax, %rbx, 8), %xmm10   # fr[v]
    
    # fr[v] - fl[v]
    subsd %xmm9, %xmm10
    
    # r * (fr[v] - fl[v])
    mulsd %xmm0, %xmm10
    
    # -r * (fr[v] - fl[v])
    xorpd %xmm11, %xmm11
    subsd %xmm10, %xmm11
    
    # c3 * (-(r * (fr[v] - fl[v])))
    mulsd %xmm4, %xmm11
    
    # c1 * u0[v]
    mulsd %xmm2, %xmm7
    
    # c2 * us[v]
    mulsd %xmm3, %xmm8
    
    # c1*u0[v] + c2*us[v]
    addsd %xmm8, %xmm7
    
    # c1*u0[v] + c2*us[v] + c3*(...flux...)
    addsd %xmm11, %xmm7
    
    # Store u[v]
    movsd %xmm7, 80(%rsp, %rbx, 8)
    
    inc %rbx
    jmp .Lcomp_u
    
.Lend_comp_u:
    # Extract u values
    movsd 80(%rsp), %xmm7   # u[0]
    movsd 88(%rsp), %xmm8   # u[1]
    movsd 96(%rsp), %xmm9   # u[2]
    movsd 104(%rsp), %xmm10 # u[3]
    movsd 112(%rsp), %xmm11 # u[4]
    
    # rho = u[0] > smalldens ? u[0] : smalldens
    movsd %xmm7, %xmm0
    comisd %xmm5, %xmm0
    jg .Lrho_ok
    movsd %xmm5, %xmm0
.Lrho_ok:
    
    # vx = u[1] / rho
    movsd %xmm8, %xmm1
    divsd %xmm0, %xmm1
    
    # vy = u[2] / rho
    movsd %xmm9, %xmm2
    divsd %xmm0, %xmm2
    
    # vz = u[3] / rho
    movsd %xmm10, %xmm3
    divsd %xmm0, %xmm3
    
    # e = u[4] / rho
    movsd %xmm11, %xmm7
    divsd %xmm0, %xmm7
    
    # e = smalle > e ? smalle : e
    comisd %xmm7, %xmm6
    jbe .Le_ok
    movsd %xmm6, %xmm7
.Le_ok:
    
    # vx*vx
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    
    # vy*vy
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    
    # vz*vz
    movsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    
    # 0.5 * (vx^2 + vy^2 + vz^2)
    movsd .Lhalf(%rip), %xmm9
    mulsd %xmm9, %xmm8
    
    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10
    
    # ei = smalle > ei ? smalle : ei
    comisd %xmm10, %xmm6
    jbe .Lei_ok
    movsd %xmm6, %xmm10
.Lei_ok:
    
    # Store results: b[DENS]=rho, b[VELX]=vx, b[VELY]=vy, b[VELZ]=vz, b[ENER]=e, b[EINT]=ei
    movsd %xmm0, 0(%r11)
    movsd %xmm1, 8(%r11)
    movsd %xmm2, 16(%r11)
    movsd %xmm3, 24(%r11)
    movsd %xmm7, 32(%r11)
    movsd %xmm10, 40(%r11)
    
    # Clean up stack
    add $120, %rsp
    
    # Next iteration
    inc %r8
    jmp .Lloop
    
.Lexit:
    add $8, %rsp
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.p2align 3
.Lhalf:
    .double 0.5
