    .file   "spark_rkupdate.s"
    .text
    .globl  spark_rkupdate
    .p2align 4

    # System V x86-64 calling convention:
    # arg1: rdi = n
    # arg2: rsi = s0
    # arg3: rdx = s
    # arg4: rcx = flux
    # arg5: xmm0 = dt
    # arg6: xmm1 = dx
    # arg7: [rsp+8*6] = c1
    # arg8: [rsp+8*7] = c2
    # arg9: [rsp+8*8] = c3
    # arg10:[rsp+8*9] = smalldens
    # arg11:[rsp+8*10]= smalle

    .type   spark_rkupdate, @function
spark_rkupdate:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save dt and dx before overwriting xmm0/xmm1
    movsd   %xmm0,        -8(%rsp)      # save dt
    movsd   %xmm1,        -16(%rsp)     # save dx

    # Load scalar arguments from stack
    # After 6 pushes, rsp is 48 bytes below original
    # Original rsp (after call) + 48 = current rsp + 48
    # arg7 (c1) is at original_rsp + 8*6 = original_rsp + 48 = current_rsp + 96
    movsd   96(%rsp),     %xmm0         # c1
    movsd   104(%rsp),    %xmm1         # c2
    movsd   112(%rsp),    %xmm2         # c3
    movsd   120(%rsp),    %xmm3         # smalldens
    movsd   128(%rsp),    %xmm4         # smalle

    # Load dt and dx
    movsd   -8(%rsp),     %xmm5         # dt
    movsd   -16(%rsp),    %xmm6         # dx

    # Compute step = -(c3 * dt) / dx
    mulsd   %xmm5,        %xmm2         # xmm2 = c3 * dt
    movsd   %xmm2,        %xmm7
    xorps   %xmm7,        %xmm7         # zero for negation
    subsd   %xmm2,        %xmm7         # xmm7 = -c3*dt
    divsd   %xmm6,        %xmm7         # xmm7 = -(c3*dt)/dx = step

    # r12 = n (copy from rdi)
    movq    %rdi,         %r12
    test    %r12,         %r12
    je      .Ldone

    # r13 = i (loop index)
    xorq    %r13,         %r13

.Lloop:
    # Compute offsets
    # i*48 for s0 and s
    # i*40 for flux
    movq    %r13,         %r14
    imulq   $48,          %r14          # r14 = i*48
    movq    %r13,         %r15
    imulq   $40,          %r15          # r15 = i*40

    # Pointers
    leaq    0(%rsi,%r14), %r8           # r8 = &s0[i]
    leaq    0(%rdx,%r14), %r9           # r9 = &s[i]
    leaq    0(%rcx,%r15), %r10          # r10 = &flux[i]
    leaq    40(%rcx,%r15), %r11         # r11 = &flux[i+1]

    # Load s0 values
    movsd   0(%r8),       %xmm12        # rho0
    movsd   8(%r8),       %xmm13        # vx0
    movsd   16(%r8),      %xmm14        # vy0
    movsd   24(%r8),      %xmm15        # vz0
    movsd   32(%r8),      %xmm16        # E0

    # Load s values (rho, vx, vy, vz, E - not e)
    movsd   0(%r9),       %xmm17        # rho
    movsd   8(%r9),       %xmm18        # vx
    movsd   16(%r9),      %xmm19        # vy
    movsd   24(%r9),      %xmm20        # vz
    movsd   32(%r9),      %xmm21        # E

    # Compute U0 components
    # U0[0] = rho0
    # U0[1] = rho0*vx0
    # U0[2] = rho0*vy0
    # U0[3] = rho0*vz0
    # U0[4] = rho0*E0
    mulsd   %xmm13,       %xmm12        # Wait, this destroys rho0. Need to be careful.
    
    # Let me use separate registers:
    # For W[0]: c1*rho0 + c2*rho + step*(flux[i+1][0]-flux[i][0])
    # For W[1]: c1*(rho0*vx0) + c2*(rho*vx) + step*(flux[i+1][1]-flux[i][1])
    # etc.

    # W[0]
    movsd   0(%r11),      %xmm22        # flux[i+1][0]
    movsd   0(%r10),      %xmm23        # flux[i][0]
    subsd   %xmm23,       %xmm22        # xmm22 = flux[i+1][0] - flux[i][0]
    mulsd   %xmm7,        %xmm22        # xmm22 = step * diff
    movsd   0(%r8),       %xmm24        # rho0
    mulsd   %xmm0,        %xmm24        # c1*rho0
    movsd   0(%r9),       %xmm25        # rho
    mulsd   %xmm1,        %xmm25        # c2*rho
    addsd   %xmm25,       %xmm24        # c1*rho0 + c2*rho
    addsd   %xmm22,       %xmm24        # W[0]

    # W[1]
    movsd   8(%r11),      %xmm22        # flux[i+1][1]
    movsd   8(%r10),      %xmm23        # flux[i][1]
    subsd   %xmm23,       %xmm22        # diff
    mulsd   %xmm7,        %xmm22        # step*diff
    movsd   0(%r8),       %xmm24        # rho0
    movsd   8(%r8),       %xmm25        # vx0
    mulsd   %xmm25,       %xmm24        # rho0*vx0
    mulsd   %xmm0,        %xmm24        # c1*(rho0*vx0)
    movsd   0(%r9),       %xmm26        # rho
    movsd   8(%r9),       %xmm27        # vx
    mulsd   %xmm27,       %xmm26        # rho*vx
    mulsd   %xmm1,        %xmm26        # c2*(rho*vx)
    addsd   %xmm26,       %xmm24        # sum
    addsd   %xmm22,       %xmm24        # W[1]

    # W[2]
    movsd   16(%r11),     %xmm22        # flux[i+1][2]
    movsd   16(%r10),     %xmm23        # flux[i][2]
    subsd   %xmm23,       %xmm22
    mulsd   %xmm7,        %xmm22
    movsd   0(%r8),       %xmm24
    movsd   16(%r8),      %xmm25
    mulsd   %xmm25,       %xmm24
    mulsd   %xmm0,        %xmm24
    movsd   0(%r9),       %xmm26
    movsd   16(%r9),      %xmm27
    mulsd   %xmm27,       %xmm26
    mulsd   %xmm1,        %xmm26
    addsd   %xmm26,       %xmm24
    addsd   %xmm22,       %xmm24        # W[2]

    # W[3]
    movsd   24(%r11),     %xmm22
    movsd   24(%r10),     %xmm23
    subsd   %xmm23,       %xmm22
    mulsd   %xmm7,        %xmm22
    movsd   0(%r8),       %xmm24
    movsd   24(%r8),      %xmm25
    mulsd   %xmm25,       %xmm24
    mulsd   %xmm0,        %xmm24
    movsd   0(%r9),       %xmm26
    movsd   24(%r9),      %xmm27
    mulsd   %xmm27,       %xmm26
    mulsd   %xmm1,        %xmm26
    addsd   %xmm26,       %xmm24
    addsd   %xmm22,       %xmm24        # W[3]

    # W[4]
    movsd   32(%r11),     %xmm22
    movsd   32(%r10),     %xmm23
    subsd   %xmm23,       %xmm22
    mulsd   %xmm7,        %xmm22
    movsd   0(%r8),       %xmm24
    movsd   32(%r8),      %xmm25
    mulsd   %xmm25,       %xmm24
    mulsd   %xmm0,        %xmm24
    movsd   0(%r9),       %xmm26
    movsd   32(%r9),      %xmm27
    mulsd   %xmm27,       %xmm26
    mulsd   %xmm1,        %xmm26
    addsd   %xmm26,       %xmm24
    addsd   %xmm22,       %xmm24        # W[4]

    # Now:
    # xmm24 has W[4], but we've lost W[0] and W[1], W[2], W[3]
    # I need to save them. Let me redo this with proper saving.
    
    # Let me restructure. I'll compute each W[k] and save it.
    
    # Restart the computation with proper register management:
    # I'll use memory or more registers.
    
    # Actually, let me just compute them one at a time and save to a local array or use more xregs.
    
    # For simplicity, let me just compute each W[k], store intermediate results, and proceed.
    # I'll recompute as needed or use a different approach.
    
    # Let me just store W[0] through W[4] in xmm registers:
    # I'll recompute each one carefully.
    
    # W[0]
    movsd   0(%r11),      %xmm10
    movsd   0(%r10),      %xmm11
    subsd   %xmm11,       %xmm10
    mulsd   %xmm7,        %xmm10
    movsd   0(%r8),       %xmm12
    mulsd   %xmm0,        %xmm12
    movsd   0(%r9),       %xmm13
    mulsd   %xmm1,        %xmm13
    addsd   %xmm13,       %xmm12
    addsd   %xmm10,       %xmm12        # W[0] in xmm12

    # W[1]
    movsd   8(%r11),      %xmm10
    movsd   8(%r10),      %xmm11
    subsd   %xmm11,       %xmm10
    mulsd   %xmm7,        %xmm10
    movsd   0(%r8),       %xmm12
    movsd   8(%r8),       %xmm13
    mulsd   %xmm13,       %xmm12
    mulsd   %xmm0,        %xmm12
    movsd   0(%r9),       %xmm14
    movsd   8(%r9),       %xmm15
    mulsd   %xmm15,       %xmm14
    mulsd   %xmm1,        %xmm14
    addsd   %xmm14,       %xmm12
    addsd   %xmm10,       %xmm12        # W[1] in xmm12 (overwritten W[0]!)
    
    # I keep overwriting. Let me use a different strategy: compute all 5 W values and save them to the stack or use all available xmm registers.
    
    # I have xmm0-xmm15 available for computation (xmm0=c1, xmm1=c2, xmm2=c3, xmm3=smalldens, xmm4=smalle, xmm5=dt, xmm6=dx, xmm7=step)
    # So I can use xmm8-xmm15 for intermediate results.
    
    # Let me recompute properly using xmm8-xmm15:
    
    # W[0] in xmm8
    movsd   0(%r11),      %xmm8
    movsd   0(%r10),      %xmm9
    subsd   %xmm9,        %xmm8
    mulsd   %xmm7,        %xmm8
    movsd   0(%r8),       %xmm10
    mulsd   %xmm0,        %xmm10
    movsd   0(%r9),       %xmm11
    mulsd   %xmm1,        %xmm11
    addsd   %xmm11,       %xmm10
    addsd   %xmm8,        %xmm10
    movsd   %xmm10,       -24(%rsp)     # save W[0]
    
    # W[1] in xmm8
    movsd   8(%r11),      %xmm8
    movsd   8(%r10),      %xmm9
    subsd   %xmm9,        %xmm8
    mulsd   %xmm7,        %xmm8
    movsd   0(%r8),       %xmm10
    movsd   8(%r8),       %xmm11
    mulsd   %xmm11,       %xmm10
    mulsd   %xmm0,        %xmm10
    movsd   0(%r9),       %xmm12
    movsd   8(%r9),       %xmm13
    mulsd   %xmm13,       %xmm12
    mulsd   %xmm1,        %xmm12
    addsd   %xmm12,       %xmm10
    addsd   %xmm8,        %xmm10
    movsd   %xmm10,       -32(%rsp)     # save W[1]
    
    # W[2] in xmm8
    movsd   16(%r11),     %xmm8
    movsd   16(%r10),     %xmm9
    subsd   %xmm9,        %xmm8
    mulsd   %xmm7,        %xmm8
    movsd   0(%r8),       %xmm10
    movsd   16(%r8),      %xmm11
    mulsd   %xmm11,       %xmm10
    mulsd   %xmm0,        %xmm10
    movsd   0(%r9),       %xmm12
    movsd   16(%r9),      %xmm13
    mulsd   %xmm13,       %xmm12
    mulsd   %xmm1,        %xmm12
    addsd   %xmm12,       %xmm10
    addsd   %xmm8,        %xmm10
    movsd   %xmm10,       -40(%rsp)     # save W[2]
    
    # W[3] in xmm8
    movsd   24(%r11),     %xmm8
    movsd   24(%r10),     %xmm9
    subsd   %xmm9,        %xmm8
    mulsd   %xmm7,        %xmm8
    movsd   0(%r8),       %xmm10
    movsd   24(%r8),      %xmm11
    mulsd   %xmm11,       %xmm10
    mulsd   %xmm0,        %xmm10
    movsd   0(%r9),       %xmm12
    movsd   24(%r9),      %xmm13
    mulsd   %xmm13,       %xmm12
    mulsd   %xmm1,        %xmm12
    addsd   %xmm12,       %xmm10
    addsd   %xmm8,        %xmm10
    movsd   %xmm10,       -48(%rsp)     # save W[3]
    
    # W[4] in xmm8
    movsd   32(%r11),     %xmm8
    movsd   32(%r10),     %xmm9
    subsd   %xmm9,        %xmm8
    mulsd   %xmm7,        %xmm8
    movsd   0(%r8),       %xmm10
    movsd   32(%r8),      %xmm11
    mulsd   %xmm11,       %xmm10
    mulsd   %xmm0,        %xmm10
    movsd   0(%r9),       %xmm12
    movsd   32(%r9),      %xmm13
    mulsd   %xmm13,       %xmm12
    mulsd   %xmm1,        %xmm12
    addsd   %xmm12,       %xmm10
    addsd   %xmm8,        %xmm10
    movsd   %xmm10,       -56(%rsp)     # save W[4]
    
    # Now compute rho', vx', vy', vz', E', e'
    # Load W[0] from stack
    movsd   -24(%rsp),    %xmm8         # W[0]
    maxsd   %xmm3,        %xmm8         # rho' = max(W[0], smalldens)
    
    # Store rho'
    movsd   %xmm8,        0(%r9)
    
    # Load W[1], W[2], W[3] and compute velocities
    movsd   -32(%rsp),    %xmm9         # W[1]
    divsd   %xmm8,        %xmm9         # vx' = W[1]/rho'
    movsd   %xmm9,        8(%r9)
    
    movsd   -40(%rsp),    %xmm9         # W[2]
    divsd   %xmm8,        %xmm9         # vy' = W[2]/rho'
    movsd   %xmm9,        16(%r9)
    
    movsd   -48(%rsp),    %xmm9         # W[3]
    divsd   %xmm8,        %xmm9         # vz' = W[3]/rho'
    movsd   %xmm9,        24(%r9)
    
    # E' = max(W[4]/rho', smalle)
    movsd   -56(%rsp),    %xmm9         # W[4]
    divsd   %xmm8,        %xmm9         # W[4]/rho'
    maxsd   %xmm4,        %xmm9         # E' = max(..., smalle)
    movsd   %xmm9,        32(%r9)
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    # Load velocities
    movsd   8(%r9),       %xmm10        # vx'
    movsd   16(%r9),      %xmm11        # vy'
    movsd   24(%r9),      %xmm12        # vz'
    
    # Compute vx'^2 + vy'^2 + vz'^2
    mulsd   %xmm10,       %xmm10        # vx'^2
    mulsd   %xmm11,       %xmm11        # vy'^2
    addsd   %xmm11,       %xmm10        # vx'^2 + vy'^2
    mulsd   %xmm12,       %xmm12        # vz'^2
    addsd   %xmm12,       %xmm10        # sum of squares
    
    # Multiply by 0.5
    movsd   $0.5,         %xmm11
    mulsd   %xmm11,       %xmm10        # 0.5 * sum of squares
    
    # e' = E' - 0.5*(...)
    movsd   32(%r9),      %xmm11        # E'
    subsd   %xmm10,       %xmm11        # E' - 0.5*(...)
    maxsd   %xmm4,        %xmm11        # e' = max(..., smalle)
    movsd   %xmm11,       40(%r9)
    
    # Next iteration
    incq    %r13
    cmpq    %r12,         %r13
    jl      .Lloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_rkupdate, .-spark_rkupdate
