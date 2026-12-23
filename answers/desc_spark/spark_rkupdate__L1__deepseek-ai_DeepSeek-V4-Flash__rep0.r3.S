    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments: rdi=n, rsi=s0, rdx=s, rcx=flux, xmm0=dt, xmm1=dx,
    #            xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
    
    # Allocate stack space for constants and temporaries
    subq   $160, %rsp
    
    # Store constants on stack
    movsd  %xmm0, 0(%rsp)       # dt
    movsd  %xmm1, 8(%rsp)       # dx
    movsd  %xmm2, 16(%rsp)      # c1
    movsd  %xmm3, 24(%rsp)      # c2
    movsd  %xmm4, 32(%rsp)      # c3
    movsd  %xmm5, 40(%rsp)      # smalldens
    movsd  %xmm6, 48(%rsp)      # smalle
    
    # Compute dt/dx and store
    movsd  0(%rsp), %xmm0
    divsd  8(%rsp), %xmm0
    movsd  %xmm0, 56(%rsp)      # dt/dx
    
    # Store 0.5 constant
    movsd  .Lhalf(%rip), %xmm0
    movsd  %xmm0, 64(%rsp)      # 0.5
    
    # Loop counter in r8 (caller-saved)
    xor    %r8, %r8             # i = 0
    
.Lloop:
    cmp    %rdi, %r8
    jae    .Ldone
    
    # Compute offsets
    mov    %r8, %r9
    imul   $48, %r9, %r9        # cell byte offset (6 doubles * 8)
    mov    %r8, %r10
    imul   $40, %r10, %r10      # face byte offset for flux[i] (5 doubles * 8)
    
    # Pointers
    lea    (%rsi,%r9), %rax     # s0 cell
    lea    (%rdx,%r9), %rbx     # s cell (use rbx temporarily)
    lea    (%rcx,%r10), %r11    # flux[i]
    lea    40(%r11), %r12       # flux[i+1]
    
    # Save rbx, r11, r12 since we'll use them
    mov    %rbx, 72(%rsp)
    mov    %r11, 80(%rsp)
    mov    %r12, 88(%rsp)
    
    # Load s0 values
    movsd  (%rax), %xmm0        # rho0
    movsd  8(%rax), %xmm1       # vx0
    movsd  16(%rax), %xmm2      # vy0
    movsd  24(%rax), %xmm3      # vz0
    movsd  32(%rax), %xmm4      # E0
    
    # Load s values
    movsd  (%rbx), %xmm5        # rho
    movsd  8(%rbx), %xmm6       # vx
    movsd  16(%rbx), %xmm7      # vy
    movsd  24(%rbx), %xmm8      # vz
    movsd  32(%rbx), %xmm9      # E
    
    # Compute U0 and store on stack
    movsd  %xmm0, 96(%rsp)      # U0[0] = rho0
    movapd %xmm0, %xmm10
    mulsd  %xmm1, %xmm10
    movsd  %xmm10, 104(%rsp)    # U0[1] = rho0*vx0
    movapd %xmm0, %xmm10
    mulsd  %xmm2, %xmm10
    movsd  %xmm10, 112(%rsp)    # U0[2] = rho0*vy0
    movapd %xmm0, %xmm10
    mulsd  %xmm3, %xmm10
    movsd  %xmm10, 120(%rsp)    # U0[3] = rho0*vz0
    movapd %xmm0, %xmm10
    mulsd  %xmm4, %xmm10
    movsd  %xmm10, 128(%rsp)    # U0[4] = rho0*E0
    
    # Compute Us and store on stack
    movsd  %xmm5, 136(%rsp)     # Us[0] = rho
    movapd %xmm5, %xmm10
    mulsd  %xmm6, %xmm10
    movsd  %xmm10, 144(%rsp)    # Us[1] = rho*vx
    movapd %xmm5, %xmm10
    mulsd  %xmm7, %xmm10
    movsd  %xmm10, %xmm11       # Us[2] = rho*vy (keep in reg)
    movapd %xmm5, %xmm10
    mulsd  %xmm8, %xmm10
    movsd  %xmm10, %xmm12       # Us[3] = rho*vz (keep in reg)
    movapd %xmm5, %xmm10
    mulsd  %xmm9, %xmm10
    movsd  %xmm10, %xmm13       # Us[4] = rho*E (keep in reg)
    
    # Reload flux pointers
    mov    80(%rsp), %r11
    mov    88(%rsp), %r12
    
    # Compute W[0]
    movsd  96(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0      # c1*U0[0]
    movsd  136(%rsp), %xmm1
    mulsd  24(%rsp), %xmm1      # c2*Us[0]
    addsd  %xmm1, %xmm0
    movsd  (%r12), %xmm1
    movsd  (%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1      # (dt/dx)*diff
    mulsd  32(%rsp), %xmm1      # c3*(dt/dx)*diff
    subsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm14        # W[0] in xmm14
    
    # Compute W[1]
    movsd  104(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movsd  144(%rsp), %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  8(%r12), %xmm1
    movsd  8(%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm15        # W[1] in xmm15
    
    # Compute W[2]
    movsd  112(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movapd %xmm11, %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  16(%r12), %xmm1
    movsd  16(%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm10        # W[2] in xmm10 (temp)
    
    # Compute W[3]
    movsd  120(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movapd %xmm12, %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%r12), %xmm1
    movsd  24(%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm9         # W[3] in xmm9 (temp)
    
    # Compute W[4]
    movsd  128(%rsp), %xmm0
    mulsd  16(%rsp), %xmm0
    movapd %xmm13, %xmm1
    mulsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  32(%r12), %xmm1
    movsd  32(%r11), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  56(%rsp), %xmm1
    mulsd  32(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm8         # W[4] in xmm8 (temp)
    
    # Compute rho' = max(W[0], smalldens)
    maxsd  40(%rsp), %xmm14
    movsd  %xmm14, %xmm7        # rho' in xmm7
    
    # Compute vx' = W[1]/rho'
    movsd  %xmm15, %xmm6
    divsd  %xmm7, %xmm6         # vx' in xmm6
    
    # Compute vy' = W[2]/rho'
    movsd  %xmm10, %xmm5
    divsd  %xmm7, %xmm5         # vy' in xmm5
    
    # Compute vz' = W[3]/rho'
    movsd  %xmm9, %xmm4
    divsd  %xmm7, %xmm4         # vz' in xmm4
    
    # Compute E' = max(W[4]/rho', smalle)
    movsd  %xmm8, %xmm3
    divsd  %xmm7, %xmm3
    maxsd  48(%rsp), %xmm3      # E' in xmm3
    
    # Compute e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    movapd %xmm6, %xmm0
    mulsd  %xmm6, %xmm0         # vx'^2
    movapd %xmm5, %xmm1
    mulsd  %xmm5, %xmm1         # vy'^2
    addsd  %xmm1, %xmm0
    movapd %xmm4, %xmm1
    mulsd  %xmm4, %xmm1         # vz'^2
    addsd  %xmm1, %xmm0
    mulsd  64(%rsp), %xmm0      # 0.5*sum
    movapd %xmm3, %xmm1
    subsd  %xmm0, %xmm1         # E' - 0.5*sum
    maxsd  48(%rsp), %xmm1      # e' in xmm1
    
    # Get s pointer back
    mov    72(%rsp), %rax
    movsd  %xmm7, (%rax)        # rho'
    movsd  %xmm6, 8(%rax)       # vx'
    movsd  %xmm5, 16(%rax)      # vy'
    movsd  %xmm4, 24(%rax)      # vz'
    movsd  %xmm3, 32(%rax)      # E'
    movsd  %xmm1, 40(%rax)      # e'
    
    inc    %r8
    jmp    .Lloop
    
.Ldone:
    addq   $160, %rsp
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
.Lhalf: .double 0.5
