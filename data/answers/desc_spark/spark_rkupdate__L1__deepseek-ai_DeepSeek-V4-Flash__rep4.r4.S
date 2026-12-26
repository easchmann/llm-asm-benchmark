.text
.globl spark_rkupdate

# spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                double dt, double dx, double c1, double c2, double c3,
#                double smalldens, double smalle)
spark_rkupdate:
    push   %rbp
    mov    %rsp, %rbp
    sub    $216, %rsp
    
    # Save all floating point constants that are in argument registers
    vmovsd %xmm0, -8(%rbp)   # dt
    vmovsd %xmm1, -16(%rbp)  # dx
    vmovsd %xmm2, -24(%rbp)  # c1
    vmovsd %xmm3, -32(%rbp)  # c2
    vmovsd %xmm4, -40(%rbp)  # c3
    vmovsd %xmm5, -48(%rbp)  # smalldens
    vmovsd %xmm6, -56(%rbp)  # smalle
    
    # Precompute dt/dx
    vdivsd %xmm1, %xmm0, %xmm15  # dt/dx
    
    xor    %rax, %rax        # i = 0
    
.Lloop:
    cmp    %rdi, %rax
    jge    .Ldone
    
    # Compute offsets
    mov    %rax, %r8
    imul   $48, %r8, %r8     # i*48 for cell data
    mov    %rax, %r9
    imul   $40, %r9, %r9     # i*40 for flux
    
    # Pointers - use caller-saved registers
    lea    (%rsi,%r8), %r10  # s0[i]
    lea    (%rdx,%r8), %r11  # s[i]
    lea    (%rcx,%r9), %rax  # flux[i]  (using rax temporarily)
    lea    40(%rax), %rbx    # flux[i+1] (using rbx temporarily)
    
    # Save flux pointers for this iteration
    mov    %rax, -64(%rbp)   # save flux[i]
    mov    %rbx, -72(%rbp)   # save flux[i+1]
    
    # Restore i from rax? No, keep i in a separate register. Let's use r8 for i and r9 for scratch.
    mov    %rax, %r8         # save i
    mov    %r9, %rax         # restore flux pointer? No, let's restructure.
    
    # Actually, let's use r8 for i, r9 for scratch
    mov    %rdi, %r9         # save n for later
    mov    %r8, %rax         # i
    imul   $48, %rax, %rax   # i*48
    lea    (%rsi,%rax), %r10 # s0[i]
    lea    (%rdx,%rax), %r11 # s[i]
    mov    %rax, -64(%rbp)   # save i*48 for later? No, we need flux offset too.
    
    # Let me restart this loop more carefully
    # i is in r8, n is in rdi (keep it there)
    # Use r10=rsi base, r11=rdx base, rcx=flux base
    
    mov    %rax, %r9         # i*48
    lea    (%rsi,%r9), %r10  # s0[i]
    lea    (%rdx,%r9), %r11  # s[i]
    
    mov    %rax, %r8         # i
    imul   $40, %r8, %r8     # i*40
    lea    (%rcx,%r8), %r9   # flux[i]
    lea    40(%r9), %rbx     # flux[i+1]
    
    # Save addresses for use
    mov    %r9, -64(%rbp)    # flux[i]
    mov    %rbx, -72(%rbp)   # flux[i+1]
    
    # Save i and n
    mov    %rax, -80(%rbp)   # save i
    mov    %rdi, -88(%rbp)   # save n
    
    # Load s0 values
    vmovsd 0(%r10), %xmm0    # rho0
    vmovsd 8(%r10), %xmm1    # vx0
    vmovsd 16(%r10), %xmm2   # vy0
    vmovsd 24(%r10), %xmm3   # vz0
    vmovsd 32(%r10), %xmm4   # E0
    
    # Load s values
    vmovsd 0(%r11), %xmm5    # rho
    vmovsd 8(%r11), %xmm6    # vx
    vmovsd 16(%r11), %xmm7   # vy
    vmovsd 24(%r11), %xmm8   # vz
    vmovsd 32(%r11), %xmm9   # E
    
    # Compute U0 values
    vmovsd %xmm0, -96(%rbp)  # save rho0
    vmulsd %xmm1, %xmm0, %xmm1  # rho0*vx0
    vmulsd %xmm2, %xmm0, %xmm2  # rho0*vy0
    vmulsd %xmm3, %xmm0, %xmm3  # rho0*vz0
    vmulsd %xmm4, %xmm0, %xmm4  # rho0*E0
    vmovsd %xmm1, -104(%rbp)  # save U0[1]
    vmovsd %xmm2, -112(%rbp)  # save U0[2]
    vmovsd %xmm3, -120(%rbp)  # save U0[3]
    vmovsd %xmm4, -128(%rbp)  # save U0[4]
    
    # Compute Us values
    vmovsd %xmm5, -136(%rbp)  # save rho
    vmulsd %xmm6, %xmm5, %xmm6  # rho*vx
    vmulsd %xmm7, %xmm5, %xmm7  # rho*vy
    vmulsd %xmm8, %xmm5, %xmm8  # rho*vz
    vmulsd %xmm9, %xmm5, %xmm9  # rho*E
    vmovsd %xmm6, -144(%rbp)  # save Us[1]
    vmovsd %xmm7, -152(%rbp)  # save Us[2]
    vmovsd %xmm8, -160(%rbp)  # save Us[3]
    vmovsd %xmm9, -168(%rbp)  # save Us[4]
    
    # Load flux pointers
    mov    -64(%rbp), %r9    # flux[i]
    mov    -72(%rbp), %rbx   # flux[i+1]
    
    # Load constants
    vmovsd -24(%rbp), %xmm14  # c1
    vmovsd -32(%rbp), %xmm13  # c2
    vmovsd -40(%rbp), %xmm12  # c3
    
    # k=0
    vmovsd 0(%rbx), %xmm10    # flux[i+1][0]
    vmovsd 0(%r9), %xmm11     # flux[i][0]
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10  # -(dt/dx)*diff
    
    vmulsd -96(%rbp), %xmm14, %xmm0   # c1*rho0
    vmulsd -136(%rbp), %xmm13, %xmm1  # c2*rho
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1      # c3*term
    vaddsd %xmm1, %xmm0, %xmm0        # W0
    vmovsd %xmm0, -176(%rbp)          # save W0
    
    # k=1
    vmovsd 8(%rbx), %xmm10
    vmovsd 8(%r9), %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    
    vmulsd -104(%rbp), %xmm14, %xmm0  # c1*U0[1]
    vmulsd -144(%rbp), %xmm13, %xmm1  # c2*Us[1]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # W1
    vmovsd %xmm0, -184(%rbp)          # save W1
    
    # k=2
    vmovsd 16(%rbx), %xmm10
    vmovsd 16(%r9), %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    
    vmulsd -112(%rbp), %xmm14, %xmm0  # c1*U0[2]
    vmulsd -152(%rbp), %xmm13, %xmm1  # c2*Us[2]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # W2
    vmovsd %xmm0, -192(%rbp)          # save W2
    
    # k=3
    vmovsd 24(%rbx), %xmm10
    vmovsd 24(%r9), %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    
    vmulsd -120(%rbp), %xmm14, %xmm0  # c1*U0[3]
    vmulsd -160(%rbp), %xmm13, %xmm1  # c2*Us[3]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # W3
    vmovsd %xmm0, -200(%rbp)          # save W3
    
    # k=4
    vmovsd 32(%rbx), %xmm10
    vmovsd 32(%r9), %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    
    vmulsd -128(%rbp), %xmm14, %xmm0  # c1*U0[4]
    vmulsd -168(%rbp), %xmm13, %xmm1  # c2*Us[4]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # W4
    vmovsd %xmm0, -208(%rbp)          # save W4
    
    # Now compute outputs
    vmovsd -48(%rbp), %xmm12   # smalldens
    vmovsd -56(%rbp), %xmm13   # smalle
    
    # rho' = max(W0, smalldens)
    vmovsd -176(%rbp), %xmm0
    vmaxsd %xmm12, %xmm0, %xmm0
    vmovsd %xmm0, 0(%r11)     # store rho'
    vmovsd %xmm0, -216(%rbp)  # save rho'
    
    # vx' = W1/rho'
    vmovsd -184(%rbp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, 8(%r11)     # store vx'
    vmovsd %xmm1, -224(%rbp)  # save vx'
    
    # vy' = W2/rho'
    vmovsd -192(%rbp), %xmm2
    vdivsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, 16(%r11)    # store vy'
    vmovsd %xmm2, -232(%rbp)  # save vy'
    
    # vz' = W3/rho'
    vmovsd -200(%rbp), %xmm3
    vdivsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, 24(%r11)    # store vz'
    
    # E' = max(W4/rho', smalle)
    vmovsd -208(%rbp), %xmm4
    vdivsd %xmm0, %xmm4, %xmm4
    vmaxsd %xmm13, %xmm4, %xmm4
    vmovsd %xmm4, 32(%r11)    # store E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    vmovsd -224(%rbp), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0     # vx'^2
    vmovsd -232(%rbp), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1     # vy'^2
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm3, %xmm3, %xmm1     # vz'^2
    vaddsd %xmm1, %xmm0, %xmm0     # sum of squares
    vmovsd .Lhalf(%rip), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0     # 0.5*sum
    vsubsd %xmm0, %xmm4, %xmm0     # E' - 0.5*sum
    vmaxsd %xmm13, %xmm0, %xmm0    # max with smalle
    vmovsd %xmm0, 40(%r11)         # store e'
    
    # Restore i and n
    mov    -80(%rbp), %rax   # restore i
    mov    -88(%rbp), %rdi   # restore n
    inc    %rax
    jmp    .Lloop
    
.Ldone:
    leave
    ret

.section .rodata
.Lhalf: .double 0.5
