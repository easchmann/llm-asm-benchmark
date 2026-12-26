.text
.globl spark_rkupdate

# spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                double dt, double dx, double c1, double c2, double c3,
#                double smalldens, double smalle)
spark_rkupdate:
    push   %rbp
    mov    %rsp, %rbp
    sub    $200, %rsp
    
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
    
    # Pointers
    lea    (%rsi,%r8), %r10  # s0[i]
    lea    (%rdx,%r8), %r11  # s[i]
    lea    (%rcx,%r9), %r12  # flux[i]
    lea    40(%r12), %r13    # flux[i+1]
    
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
    
    # Compute U0 values: rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0
    vmovsd %xmm0, -64(%rbp)  # save rho0
    vmulsd %xmm1, %xmm0, %xmm1  # rho0*vx0
    vmulsd %xmm2, %xmm0, %xmm2  # rho0*vy0
    vmulsd %xmm3, %xmm0, %xmm3  # rho0*vz0
    vmulsd %xmm4, %xmm0, %xmm4  # rho0*E0
    vmovsd %xmm1, -72(%rbp)  # save U0[1]
    vmovsd %xmm2, -80(%rbp)  # save U0[2]
    vmovsd %xmm3, -88(%rbp)  # save U0[3]
    vmovsd %xmm4, -96(%rbp)  # save U0[4]
    
    # Compute Us values: rho, rho*vx, rho*vy, rho*vz, rho*E
    vmovsd %xmm5, -104(%rbp) # save rho
    vmulsd %xmm6, %xmm5, %xmm6  # rho*vx
    vmulsd %xmm7, %xmm5, %xmm7  # rho*vy
    vmulsd %xmm8, %xmm5, %xmm8  # rho*vz
    vmulsd %xmm9, %xmm5, %xmm9  # rho*E
    vmovsd %xmm6, -112(%rbp) # save Us[1]
    vmovsd %xmm7, -120(%rbp) # save Us[2]
    vmovsd %xmm8, -128(%rbp) # save Us[3]
    vmovsd %xmm9, -136(%rbp) # save Us[4]
    
    # Compute W[k] for k=0..4 using formula:
    # W[k] = c1*U0[k] + c2*Us[k] + c3 * (-(dt/dx)*(flux[i+1][k]-flux[i][k]))
    
    # Load constants
    vmovsd -24(%rbp), %xmm14  # c1
    vmovsd -32(%rbp), %xmm13  # c2
    vmovsd -40(%rbp), %xmm12  # c3
    
    # k=0: U0[0]=rho0, Us[0]=rho
    vmovsd 0(%r13), %xmm10    # flux[i+1][0]
    vmovsd 0(%r12), %xmm11    # flux[i][0]
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10  # dt/dx * diff
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10  # -(dt/dx)*diff
    
    vmulsd -64(%rbp), %xmm14, %xmm0   # c1*rho0
    vmulsd -104(%rbp), %xmm13, %xmm1  # c2*rho
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1      # c3*term
    vaddsd %xmm1, %xmm0, %xmm0        # W0
    vmovsd %xmm0, -144(%rbp)          # save W0
    
    # k=1: U0[1]=rho0*vx0, Us[1]=rho*vx
    vmovsd 8(%r13), %xmm10
    vmovsd 8(%r12), %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    
    vmulsd -72(%rbp), %xmm14, %xmm0   # c1*U0[1]
    vmulsd -112(%rbp), %xmm13, %xmm1  # c2*Us[1]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # W1
    vmovsd %xmm0, -152(%rbp)          # save W1
    
    # k=2
    vmovsd 16(%r13), %xmm10
    vmovsd 16(%r12), %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    
    vmulsd -80(%rbp), %xmm14, %xmm0   # c1*U0[2]
    vmulsd -120(%rbp), %xmm13, %xmm1  # c2*Us[2]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # W2
    vmovsd %xmm0, -160(%rbp)          # save W2
    
    # k=3
    vmovsd 24(%r13), %xmm10
    vmovsd 24(%r12), %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    
    vmulsd -88(%rbp), %xmm14, %xmm0   # c1*U0[3]
    vmulsd -128(%rbp), %xmm13, %xmm1  # c2*Us[3]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # W3
    vmovsd %xmm0, -168(%rbp)          # save W3
    
    # k=4
    vmovsd 32(%r13), %xmm10
    vmovsd 32(%r12), %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    
    vmulsd -96(%rbp), %xmm14, %xmm0   # c1*U0[4]
    vmulsd -136(%rbp), %xmm13, %xmm1  # c2*Us[4]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # W4
    vmovsd %xmm0, -176(%rbp)          # save W4
    
    # Now compute outputs
    vmovsd -48(%rbp), %xmm12   # smalldens
    vmovsd -56(%rbp), %xmm13   # smalle
    
    # rho' = max(W0, smalldens)
    vmovsd -144(%rbp), %xmm0
    vmaxsd %xmm12, %xmm0, %xmm0
    vmovsd %xmm0, 0(%r11)     # store rho'
    vmovsd %xmm0, -184(%rbp)  # save rho'
    
    # vx' = W1/rho'
    vmovsd -152(%rbp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, 8(%r11)     # store vx'
    vmovsd %xmm1, -192(%rbp)  # save vx'
    
    # vy' = W2/rho'
    vmovsd -160(%rbp), %xmm2
    vdivsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, 16(%r11)    # store vy'
    vmovsd %xmm2, -200(%rbp)  # save vy'
    
    # vz' = W3/rho'
    vmovsd -168(%rbp), %xmm3
    vdivsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, 24(%r11)    # store vz'
    
    # E' = max(W4/rho', smalle)
    vmovsd -176(%rbp), %xmm4
    vdivsd %xmm0, %xmm4, %xmm4
    vmaxsd %xmm13, %xmm4, %xmm4
    vmovsd %xmm4, 32(%r11)    # store E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    vmovsd -192(%rbp), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0     # vx'^2
    vmovsd -200(%rbp), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1     # vy'^2
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm3, %xmm3, %xmm1     # vz'^2
    vaddsd %xmm1, %xmm0, %xmm0     # sum of squares
    vmovsd .Lhalf(%rip), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0     # 0.5*sum
    vsubsd %xmm0, %xmm4, %xmm0     # E' - 0.5*sum
    vmaxsd %xmm13, %xmm0, %xmm0    # max with smalle
    vmovsd %xmm0, 40(%r11)         # store e'
    
    inc    %rax
    jmp    .Lloop
    
.Ldone:
    leave
    ret

.section .rodata
.Lhalf: .double 0.5
