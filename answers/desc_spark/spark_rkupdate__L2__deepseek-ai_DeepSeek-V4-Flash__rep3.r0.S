    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    #   rdi = n
    #   rsi = s0
    #   rdx = s
    #   rcx = flux
    #   xmm0 = dt
    #   xmm1 = dx
    #   xmm2 = c1
    #   xmm3 = c2
    #   xmm4 = c3
    #   xmm5 = smalldens
    #   xmm6 = smalle

    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $64, %rsp

    # Save constants in XMM registers (callee-saved)
    vmovupd %xmm4, 32(%rsp)    # c3
    vmovupd %xmm5, 16(%rsp)    # smalldens
    vmovupd %xmm6, 48(%rsp)    # smalle

    # Compute theta = c * dt
    # We'll use c3 * dt (c3 is the theta coefficient)
    vmulpd  %xmm4, %xmm0, %xmm7  # theta = c3*dt

    # Load coefficients a=c1, b=c2
    vmovapd %xmm2, %xmm8   # c1
    vmovapd %xmm3, %xmm9   # c2

    # Precompute 1/dx
    vmovapd %xmm1, %xmm10
    # We'll compute reciprocal later if needed

    # Loop over cells
    xor    %r8, %r8        # i = 0
    mov    %rdi, %r9       # n
    test   %r9, %r9
    jle    .done

.cell_loop:
    # Cell i: index = 6*i
    mov    %r8, %rax
    imul   $6, %rax, %rax
    lea    (%rsi,%rax,8), %r10   # s0 + 6*i*8
    lea    (%rdx,%rax,8), %r11   # s  + 6*i*8

    # Load s0 values: rho0, vx0, vy0, vz0, q0, e0 (ignored)
    vmovupd (%r10), %ymm0       # rho0, vx0, vy0, vz0
    vmovupd 32(%r10), %ymm1     # q0, e0, (padding)
    # Extract scalars
    vmovapd %ymm0, %ymm2        # copy
    vpermilpd $0, %ymm2, %ymm2  # rho0 (low)
    vmovapd %ymm2, %xmm11       # rho0
    vpermilpd $0x3, %ymm0, %ymm2 # vx0
    vmovapd %ymm2, %xmm12       # vx0
    vpermilpd $0x2, %ymm0, %ymm2 # vy0
    vmovapd %ymm2, %xmm13       # vy0
    vpermilpd $0x1, %ymm0, %ymm2 # vz0
    vmovapd %ymm2, %xmm14       # vz0
    # q0 is next
    vmovapd %ymm1, %xmm15       # q0

    # Load s values: rho, vx, vy, vz, q (updated)
    vmovupd (%r11), %ymm3       # rho, vx, vy, vz
    vmovupd 32(%r11), %ymm4     # q, (unused)
    vpermilpd $0, %ymm3, %ymm2  # rho
    vmovapd %ymm2, %xmm11       # save rho (for temp)
    vpermilpd $0x3, %ymm3, %ymm2 # vx
    vmovapd %ymm2, %xmm12
    vpermilpd $0x2, %ymm3, %ymm2 # vy
    vmovapd %ymm2, %xmm13
    vpermilpd $0x1, %ymm3, %ymm2 # vz
    vmovapd %ymm2, %xmm14
    vmovapd %ymm4, %xmm15       # q

    # Compute U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)
    # We'll keep in registers: xmm16=rho0, xmm17=rho0*vx0, etc.
    vmovapd %xmm11, %xmm16      # rho0
    vmovapd %xmm12, %xmm17      # vx0
    vmulpd  %xmm16, %xmm17, %xmm17  # rho0*vx0
    vmovapd %xmm13, %xmm18      # vy0
    vmulpd  %xmm16, %xmm18, %xmm18  # rho0*vy0
    vmovapd %xmm14, %xmm19      # vz0
    vmulpd  %xmm16, %xmm19, %xmm19  # rho0*vz0
    vmovapd %xmm15, %xmm20      # q0
    vmulpd  %xmm16, %xmm20, %xmm20  # rho0*q0

    # Compute Us = (rho, rho*vx, rho*vy, rho*vz, rho*q)
    # Load s values again (we overwrote some)
    vmovupd (%r11), %ymm3
    vpermilpd $0, %ymm3, %xmm21 # rho
    vpermilpd $0x3, %ymm3, %xmm22 # vx
    vpermilpd $0x2, %ymm3, %xmm23 # vy
    vpermilpd $0x1, %ymm3, %xmm24 # vz
    vmovupd 32(%r11), %ymm4
    vmovapd %ymm4, %xmm25       # q

    # Store rho_s for later
    vmovapd %xmm21, %xmm26

    vmulpd  %xmm21, %xmm22, %xmm22  # rho*vx
    vmulpd  %xmm21, %xmm23, %xmm23  # rho*vy
    vmulpd  %xmm21, %xmm24, %xmm24  # rho*vz
    vmulpd  %xmm21, %xmm25, %xmm25  # rho*q

    # Compute theta * (-DF)  = -theta * (F^+ - F^-)/dx
    # Face indices: i (left) and i+1 (right)
    # flux layout: 5*(n+1) elements, face f at 5*f
    # For face i: flux + 5*i
    # For face i+1: flux + 5*(i+1)
    mov    %r8, %rax
    imul   $5, %rax, %rax
    lea    (%rcx,%rax,8), %r12    # flux + 5*i*8
    lea    40(%r12), %r13         # flux + 5*(i+1)*8

    # Load F^+ and F^-
    vmovupd (%r12), %ymm5       # F^+ (5 values, but ymm=4 doubles + padding)
    vmovupd 32(%r12), %ymm6     # next 4 (but only 5th matters)
    vmovupd (%r13), %ymm7       # F^- (4)
    vmovupd 32(%r13), %ymm8     # next 4

    # We need 5 components. We'll handle first 4 with ymm, 5th separately.
    # Compute diff = F^+ - F^-
    vsubpd  %ymm7, %ymm5, %ymm9    # diff for first 4
    vsubpd  %ymm8, %ymm6, %ymm10   # diff for last 5th

    # Multiply by theta/dx
    vmovapd %xmm1, %xmm11      # dx
    # Compute 1/dx
    vdivpd  %xmm11, %xmm11, %xmm11  # 1 (temporary, not correct)
    # Instead, use scalar reciprocal
    movsd   %xmm1, %xmm11
    vdivsd  %xmm1, %xmm11, %xmm11  # 1/dx
    vmovapd %xmm7, %xmm12          # theta
    vmovapd %xmm11, %xmm13         # 1/dx
    vmulpd  %xmm13, %xmm12, %xmm12 # theta/dx

    # Scale diff by -theta/dx
    vxorpd  %xmm14, %xmm14, %xmm14
    vsubpd  %xmm12, %xmm14, %xmm12 # -theta/dx
    vbroadcastsd %xmm12, %ymm13
    vmulpd  %ymm13, %ymm9, %ymm9   # -theta/dx * diff first4
    vbroadcastsd %xmm12, %ymm14
    vmulpd  %ymm14, %ymm10, %ymm10 # -theta/dx * diff last

    # Now compute U = a*U0 + b*Us + theta*(-DF)
    # Handle first 4 components (rho, mx, my, mz) using ymm
    # We'll build ymm0 = (a*rho0 + b*rho_s + term1, a*rho0*vx0 + b*rho_s*vx_s + term2, ...)
    # Use ymm registers carefully
    vmovapd %ymm16,%ymm20      # rho0, vx0, vy0, vz0 but scaled
    # Actually we need separate scalars for a,b. Let's do per-component.

    # Component 0: rho
    vmovapd %xmm16, %xmm0       # rho0
    vmovapd %xmm26, %xmm1       # rho_s
    vmovapd %xmm0, %xmm2
    vmulpd  %xmm8, %xmm0, %xmm0 # a*rho0
    vmulpd  %xmm9, %xmm1, %xmm1 # b*rho_s
    vaddpd  %xmm0, %xmm1, %xmm0
    # Add term from flux (diff[0])
    vmovapd %ymm9, %ymm2
    vpermilpd $0, %ymm2, %xmm2  # diff[0]
    vaddpd  %xmm0, %xmm2, %xmm0 # U_rho

    # Component 1: mx
    vmovapd %xmm17, %xmm1       # rho0*vx0
    vmovapd %xmm22, %xmm2       # rho_s*vx_s
    vmulpd  %xmm8, %xmm1, %xmm1
    vmulpd  %xmm9, %xmm2, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1
    vpermilpd $0x3, %ymm9, %xmm2 # diff[1]
    vaddpd  %xmm1, %xmm2, %xmm1 # U_mx

    # Component 2: my
    vmovapd %xmm18, %xmm2       # rho0*vy0
    vmovapd %xmm23, %xmm3       # rho_s*vy_s
    vmulpd  %xmm8, %xmm2, %xmm2
    vmulpd  %xmm9, %xmm3, %xmm3
    vaddpd  %xmm2, %xmm3, %xmm2
    vpermilpd $0x2, %ymm9, %xmm3 # diff[2]
    vaddpd  %xmm2, %xmm3, %xmm2 # U_my

    # Component 3: mz
    vmovapd %xmm19, %xmm3       # rho0*vz0
    vmovapd %xmm24, %xmm4       # rho_s*vz_s
    vmulpd  %xmm8, %xmm3, %xmm3
    vmulpd  %xmm9, %xmm4, %xmm4
    vaddpd  %xmm3, %xmm4, %xmm3
    vpermilpd $0x1, %ymm9, %xmm4 # diff[3]
    vaddpd  %xmm3, %xmm4, %xmm3 # U_mz

    # Component 4: E
    vmovapd %xmm20, %xmm4       # rho0*q0
    vmovapd %xmm25, %xmm5       # rho_s*q_s
    vmulpd  %xmm8, %xmm4, %xmm4
    vmulpd  %xmm9, %xmm5, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm4
    vmovapd %ymm10, %ymm5
    vpermilpd $0, %ymm5, %xmm5   # diff[4]
    vaddpd  %xmm4, %xmm5, %xmm4 # U_E

    # Now we have U in xmm0=rho~, xmm1=mx~, xmm2=my~, xmm3=mz~, xmm4=E~

    # Step: rho+ = max(rho~, rho_min)
    vmovapd 16(%rsp), %xmm5   # rho_min
    vmaxsd  %xmm5, %xmm0, %xmm0   # rho+

    # u+ = m~ / rho+
    vdivsd  %xmm0, %xmm1, %xmm5   # vx+
    vdivsd  %xmm0, %xmm2, %xmm6   # vy+
    vdivsd  %xmm0, %xmm3, %xmm7   # vz+

    # q+ = max(e_min, E~/rho+)
    vmovapd 48(%rsp), %xmm8   # e_min
    vdivsd  %xmm0, %xmm4, %xmm9   # E~/rho+
    vmaxsd  %xmm8, %xmm9, %xmm9   # q+

    # k+ = 0.5*(vx^2+vy^2+vz^2)
    vmulpd  %xmm5, %xmm5, %xmm10  # vx^2
    vmulpd  %xmm6, %xmm6, %xmm11  # vy^2
    vmulpd  %xmm7, %xmm7, %xmm12  # vz^2
    vaddpd  %xmm10, %xmm11, %xmm10
    vaddpd  %xmm10, %xmm12, %xmm10
    vmulpd  %xmm10, %xmm10, %xmm10 # 2*k (temp)
    vmovapd %xmm10, %xmm11
    vaddpd  %xmm11, %xmm11, %xmm12 # 2*k
    vmovapd %xmm12, %xmm10
    vdivpd  %xmm10, %xmm10, %xmm10 # k (0.5*2*k = k)

    # e+ = max(e_min, q+ - k+)
    vsubpd  %xmm10, %xmm9, %xmm11  # q+ - k+
    vmaxsd  %xmm8, %xmm11, %xmm11  # e+

    # Store results
    vmovupd %xmm0, (%r11)      # rho+
    vmovupd %xmm5, 8(%r11)     # vx+
    vmovupd %xmm6, 16(%r11)    # vy+
    vmovupd %xmm7, 24(%r11)    # vz+
    vmovupd %xmm9, 32(%r11)    # q+
    vmovupd %xmm11, 40(%r11)   # e+

    inc    %r8
    cmp    %r9, %r8
    jl     .cell_loop

.done:
    add    $64, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size spark_rkupdate, .-spark_rkupdate
