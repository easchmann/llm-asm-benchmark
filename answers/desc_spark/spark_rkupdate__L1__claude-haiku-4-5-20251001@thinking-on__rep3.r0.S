.globl spark_rkupdate
spark_rkupdate:
    # Parameters (System V AMD64 ABI):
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
    
    test    rdi, rdi
    jz      .Lreturn
    
    push    %rbx
    sub     $144, %rsp
    
    # Save coefficients and parameters on stack
    movsd   %xmm2, 0(%rsp)      # c1
    movsd   %xmm3, 8(%rsp)      # c2
    movsd   %xmm4, 16(%rsp)     # c3
    movsd   %xmm5, 24(%rsp)     # smalldens
    movsd   %xmm6, 32(%rsp)     # smalle
    
    # Compute dt/dx
    movsd   %xmm0, %xmm7
    divsd   %xmm1, %xmm7
    movsd   %xmm7, 40(%rsp)     # dt/dx
    
    xor     r8, r8              # loop counter i = 0
    
.Lloop:
    cmp     r8, rdi
    jge     .Ldone
    
    # Compute byte offsets
    mov     r8, r9
    imul    $48, r9             # r9 = 48*i (offset in s0/s)
    
    mov     r8, r10
    imul    $40, r10            # r10 = 40*i (offset in flux for face i)
    
    # Load s0[i] into xmm0-xmm4
    movsd   0(rsi,r9), %xmm0    # rho0
    movsd   8(rsi,r9), %xmm1    # vx0
    movsd   16(rsi,r9), %xmm2   # vy0
    movsd   24(rsi,r9), %xmm3   # vz0
    movsd   32(rsi,r9), %xmm4   # E0
    
    # Load s[i] into xmm5-xmm9
    movsd   0(rdx,r9), %xmm5    # rho
    movsd   8(rdx,r9), %xmm6    # vx
    movsd   16(rdx,r9), %xmm7   # vy
    movsd   24(rdx,r9), %xmm8   # vz
    movsd   32(rdx,r9), %xmm9   # E
    
    # Compute W[0] = c1*rho0 + c2*rho + c3*(-(dt/dx)*(flux_right[0]-flux_left[0]))
    movsd   %xmm0, %xmm10
    mulsd   0(%rsp), %xmm10     # c1*rho0
    movsd   %xmm5, %xmm11
    mulsd   8(%rsp), %xmm11     # c2*rho
    addsd   %xmm11, %xmm10
    
    movsd   0(rcx,r10), %xmm11
    movsd   40(rcx,r10), %xmm12
    subsd   %xmm11, %xmm12      # flux[i+1][0] - flux[i][0]
    movsd   40(%rsp), %xmm11
    mulsd   %xmm11, %xmm12
    negsd   %xmm12              # -(dt/dx)*difference
    mulsd   16(%rsp), %xmm12    # c3*...
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 48(%rsp)    # W[0]
    
    # Compute W[1] = c1*(rho0*vx0) + c2*(rho*vx) + c3*(-(dt/dx)*(flux_right[1]-flux_left[1]))
    movsd   %xmm0, %xmm10
    mulsd   %xmm1, %xmm10       # rho0*vx0
    mulsd   0(%rsp), %xmm10     # c1*...
    movsd   %xmm5, %xmm11
    mulsd   %xmm6, %xmm11       # rho*vx
    mulsd   8(%rsp), %xmm11     # c2*...
    addsd   %xmm11, %xmm10
    
    movsd   8(rcx,r10), %xmm11
    movsd   48(rcx,r10), %xmm12
    subsd   %xmm11, %xmm12
    movsd   40(%rsp), %xmm11
    mulsd   %xmm11, %xmm12
    negsd   %xmm12
    mulsd   16(%rsp), %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 56(%rsp)    # W[1]
    
    # Compute W[2] = c1*(rho0*vy0) + c2*(rho*vy) + c3*(-(dt/dx)*(flux_right[2]-flux_left[2]))
    movsd   %xmm0, %xmm10
    mulsd   %xmm2, %xmm10
    mulsd   0(%rsp), %xmm10
    movsd   %xmm5, %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   8(%rsp), %xmm11
    addsd   %xmm11, %xmm10
    
    movsd   16(rcx,r10), %xmm11
    movsd   56(rcx,r10), %xmm12
    subsd   %xmm11, %xmm12
    movsd   40(%rsp), %xmm11
    mulsd   %xmm11, %xmm12
    negsd   %xmm12
    mulsd   16(%rsp), %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 64(%rsp)    # W[2]
    
    # Compute W[3] = c1*(rho0*vz0) + c2*(rho*vz) + c3*(-(dt/dx)*(flux_right[3]-flux_left[3]))
    movsd   %xmm0, %xmm10
    mulsd   %xmm3, %xmm10
    mulsd   0(%rsp), %xmm10
    movsd   %xmm5, %xmm11
    mulsd   %xmm8, %xmm11
    mulsd   8(%rsp), %xmm11
    addsd   %xmm11, %xmm10
    
    movsd   24(rcx,r10), %xmm11
    movsd   64(rcx,r10), %xmm12
    subsd   %xmm11, %xmm12
    movsd   40(%rsp), %xmm11
    mulsd   %xmm11, %xmm12
    negsd   %xmm12
    mulsd   16(%rsp), %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 72(%rsp)    # W[3]
    
    # Compute W[4] = c1*(rho0*E0) + c2*(rho*E) + c3*(-(dt/dx)*(flux_right[4]-flux_left[4]))
    movsd   %xmm0, %xmm10
    mulsd   %xmm4, %xmm10
    mulsd   0(%rsp), %xmm10
    movsd   %xmm5, %xmm11
    mulsd   %xmm9, %xmm11
    mulsd   8(%rsp), %xmm11
    addsd   %xmm11, %xmm10
    
    movsd   32(rcx,r10), %xmm11
    movsd   72(rcx,r10), %xmm12
    subsd   %xmm11, %xmm12
    movsd   40(%rsp), %xmm11
    mulsd   %xmm11, %xmm12
    negsd   %xmm12
    mulsd   16(%rsp), %xmm12
    addsd   %xmm12, %xmm10
    movsd   %xmm10, 80(%rsp)    # W[4]
    
    # rho' = max(W[0], smalldens)
    movsd   48(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 88(%rsp)     # rho'
    
    # vx' = W[1] / rho'
    movsd   56(%rsp), %xmm0
    divsd   88(%rsp), %xmm0
    movsd   %xmm0, 96(%rsp)     # vx'
    
    # vy' = W[2] / rho'
    movsd   64(%rsp), %xmm0
    divsd   88(%rsp), %xmm0
    movsd   %xmm0, 104(%rsp)    # vy'
    
    # vz' = W[3] / rho'
    movsd   72(%rsp), %xmm0
    divsd   88(%rsp), %xmm0
    movsd   %xmm0, 112(%rsp)    # vz'
    
    # E' = max(W[4] / rho', smalle)
    movsd   80(%rsp), %xmm0
    divsd   88(%rsp), %xmm0
    movsd   32(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 120(%rsp)    # E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd   96(%rsp), %xmm0
    mulsd   %xmm0, %xmm0        # vx'^2
    
    movsd   104(%rsp), %xmm1
    mulsd   %xmm1, %xmm1        # vy'^2
    addsd   %xmm1, %xmm0
    
    movsd   112(%rsp), %xmm1
    mulsd   %xmm1, %xmm1        # vz'^2
    addsd   %xmm1, %xmm0        # sum of squares
    
    # Multiply by 0.5
    mov     $0x3fe0000000000000, %rbx
    movq    %rbx, %xmm1
    mulsd   %xmm1, %xmm0        # 0.5 * sum_of_squares
    
    movsd   120(%rsp), %xmm1    # E'
    subsd   %xmm0, %xmm1        # E' - kin_energy
    
    movsd   32(%rsp), %xmm0     # smalle
    maxsd   %xmm0, %xmm1
    
    # Store results to s[i]
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 0(rdx,r9)    # rho'
    
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, 8(rdx,r9)    # vx'
    
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 16(rdx,r9)   # vy'
    
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 24(rdx,r9)   # vz'
    
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 32(rdx,r9)   # E'
    
    movsd   %xmm1, 40(rdx,r9)   # e'
    
    inc     r8
    jmp     .Lloop
    
.Ldone:
    add     $144, %rsp
    pop     %rbx
    
.Lreturn:
    ret
