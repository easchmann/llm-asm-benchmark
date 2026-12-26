.section .text
.globl spark_rkupdate

spark_rkupdate:
    # Arguments:
    # rdi: n (long)
    # rsi: s0 (const double*)
    # rdx: s (double*)
    # rcx: flux (const double*)
    # xmm0: dt (double)
    # xmm1: dx (double)
    # xmm2: c1 (double)
    # xmm3: c2 (double)
    # xmm4: c3 (double)
    # xmm5: smalldens (double)
    # xmm6: smalle (double)
    
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    push %rbx
    push %r12
    
    # Save FP arguments to stack
    movsd %xmm0, -8(%rbp)   # dt
    movsd %xmm1, -16(%rbp)  # dx
    movsd %xmm2, -24(%rbp)  # c1
    movsd %xmm3, -32(%rbp)  # c2
    movsd %xmm4, -40(%rbp)  # c3
    movsd %xmm5, -48(%rbp)  # smalldens
    movsd %xmm6, -56(%rbp)  # smalle
    
    # Precompute c3*dt/dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)
    
    # Precompute 2.0 for velocity calculations
    mov $2, %rax
    cvtsi2sd %rax, %xmm0
    movsd %xmm0, -72(%rbp)
    
    test %rdi, %rdi
    jle .Ldone
    
    xor %r8, %r8            # i = 0
    
.Lcell_loop:
    cmp %r8, %rdi
    jge .Ldone
    
    # Compute byte offsets for arrays
    mov %r8, %r9
    imul $48, %r9           # 6*i*8 (bytes)
    mov %r8, %r10
    imul $40, %r10          # 5*i*8 (bytes)
    
    # Load s0[6*i+0:5]
    movsd 0(%rsi, %r9), %xmm0
    movsd 8(%rsi, %r9), %xmm1
    movsd 16(%rsi, %r9), %xmm2
    movsd 24(%rsi, %r9), %xmm3
    movsd 32(%rsi, %r9), %xmm4
    
    movsd %xmm0, -80(%rbp)
    movsd %xmm1, -88(%rbp)
    movsd %xmm2, -96(%rbp)
    movsd %xmm3, -104(%rbp)
    movsd %xmm4, -112(%rbp)
    
    # Load s[6*i+0:5]
    movsd 0(%rdx, %r9), %xmm0
    movsd 8(%rdx, %r9), %xmm1
    movsd 16(%rdx, %r9), %xmm2
    movsd 24(%rdx, %r9), %xmm3
    movsd 32(%rdx, %r9), %xmm4
    
    movsd %xmm0, -120(%rbp)
    movsd %xmm1, -128(%rbp)
    movsd %xmm2, -136(%rbp)
    movsd %xmm3, -144(%rbp)
    movsd %xmm4, -152(%rbp)
    
    # Load flux[5*i+0:5] (left face)
    movsd 0(%rcx, %r10), %xmm0
    movsd 8(%rcx, %r10), %xmm1
    movsd 16(%rcx, %r10), %xmm2
    movsd 24(%rcx, %r10), %xmm3
    movsd 32(%rcx, %r10), %xmm4
    
    movsd %xmm0, -160(%rbp)
    movsd %xmm1, -168(%rbp)
    movsd %xmm2, -176(%rbp)
    movsd %xmm3, -184(%rbp)
    movsd %xmm4, -192(%rbp)
    
    # Load flux[5*(i+1)+0:5] (right face)
    mov %r10, %r11
    add $40, %r11
    
    movsd 0(%rcx, %r11), %xmm0
    movsd 8(%rcx, %r11), %xmm1
    movsd 16(%rcx, %r11), %xmm2
    movsd 24(%rcx, %r11), %xmm3
    movsd 32(%rcx, %r11), %xmm4
    
    movsd %xmm0, -200(%rbp)
    movsd %xmm1, -208(%rbp)
    movsd %xmm2, -216(%rbp)
    movsd %xmm3, -224(%rbp)
    movsd %xmm4, -232(%rbp)
    
    # Compute new_mass = c1*rho_s0 + c2*rho_s - c3*dt/dx*(flux_r[0] - flux_l[0])
    movsd -24(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd -32(%rbp), %xmm0
    movsd -120(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    
    addsd %xmm1, %xmm2
    
    movsd -200(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    
    subsd %xmm1, %xmm2
    
    movsd -48(%rbp), %xmm0
    maxsd %xmm0, %xmm2
    
    movsd %xmm2, -240(%rbp)
    
    # Compute new_px = c1*(rho_s0*vx_s0) + c2*(rho_s*vx_s) - c3*dt/dx*(flux_r[1] - flux_l[1])
    movsd -24(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -32(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -128(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    
    addsd %xmm3, %xmm2
    
    movsd -208(%rbp), %xmm0
    movsd -168(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    
    subsd %xmm1, %xmm2
    
    movsd %xmm2, -248(%rbp)
    
    # Compute new_py
    movsd -24(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -32(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -136(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    
    addsd %xmm3, %xmm2
    
    movsd -216(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    
    subsd %xmm1, %xmm2
    
    movsd %xmm2, -256(%rbp)
    
    # Compute new_pz
    movsd -24(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -32(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -144(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    
    addsd %xmm3, %xmm2
    
    movsd -224(%rbp), %xmm0
    movsd -184(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    
    subsd %xmm1, %xmm2
    
    movsd %xmm2, -264(%rbp)
    
    # Compute new_energy
    movsd -24(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -32(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -152(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    
    addsd %xmm3, %xmm2
    
    movsd -232(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    
    subsd %xmm1, %xmm2
    
    movsd %xmm2, -272(%rbp)
    
    # Convert to primitive: new_rho = max(new_mass, smalldens)
    movsd -240(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)
    
    # new_vx = new_px / new_rho
    movsd -248(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -288(%rbp)
    
    # new_vy = new_py / new_rho
    movsd -256(%rbp), %xmm1
    movsd -280(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, -296(%rbp)
    
    # new_vz = new_pz / new_rho
    movsd -264(%rbp), %xmm1
    movsd -280(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, -304(%rbp)
    
    # new_E = max(new_energy / new_rho, smalle)
    movsd -272(%rbp), %xmm1
    movsd -280(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)
    
    # new_Ei = max(new_E - 0.5*v_mag_sq, smalle)
    movsd -288(%rbp), %xmm0
    movsd -296(%rbp), %xmm1
    movsd -304(%rbp), %xmm2
    
    mulsd %xmm0, %xmm0      # vx^2
    mulsd %xmm1, %xmm1      # vy^2
    addsd %xmm1, %xmm0
    mulsd %xmm2, %xmm2      # vz^2
    addsd %xmm2, %xmm0      # v_mag_sq
    
    movsd -72(%rbp), %xmm1
    divsd %xmm1, %xmm0      # v_mag_sq / 2
    
    movsd -312(%rbp), %xmm1
    subsd %xmm0, %xmm1      # new_E - v_mag_sq/2
    
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    movsd %xmm1, -320(%rbp)
    
    # Store results in s[6*i:6*i+6]
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 0(%rdx, %r9)
    
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 8(%rdx, %r9)
    
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 16(%rdx, %r9)
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 24(%rdx, %r9)
    
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 32(%rdx, %r9)
    
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 40(%rdx, %r9)
    
    inc %r8
    jmp .Lcell_loop
    
.Ldone:
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
