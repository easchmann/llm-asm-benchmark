.text
.globl spark_rkupdate

# spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                double dt, double dx, double c1, double c2, double c3,
#                double smalldens, double smalle)
spark_rkupdate:
    push   %rbp
    mov    %rsp, %rbp
    sub    $128, %rsp
    
    # Save callee-saved registers
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    # Store floating-point arguments
    vmovsd %xmm0, -8(%rbp)    # dt
    vmovsd %xmm1, -16(%rbp)   # dx
    vmovsd %xmm2, -24(%rbp)   # c1
    vmovsd %xmm3, -32(%rbp)   # c2
    vmovsd %xmm4, -40(%rbp)   # c3
    vmovsd %xmm5, -48(%rbp)   # smalldens
    vmovsd %xmm6, -56(%rbp)   # smalle
    
    # Keep n, s0, s, flux in callee-saved registers
    mov    %rdi, %r12         # n
    mov    %rsi, %r13         # s0
    mov    %rdx, %r14         # s
    mov    %rcx, %r15         # flux
    
    # Compute dt/dx
    movsd  -8(%rbp), %xmm0
    movsd  -16(%rbp), %xmm1
    divsd  %xmm1, %xmm0
    movsd  %xmm0, -64(%rbp)   # dt/dx
    
    xor    %r11, %r11         # i = 0
    
.Lloop:
    cmp    %r12, %r11
    jge    .Ldone
    
    # Compute offsets
    mov    %r11, %rax
    imul   $48, %rax, %rax    # i*48 for cell data
    mov    %r11, %rbx
    imul   $40, %rbx, %rbx    # i*40 for flux
    
    # Pointers
    lea    (%r13,%rax), %r8   # s0[i]
    lea    (%r14,%rax), %r9   # s[i]
    lea    (%r15,%rbx), %r10  # flux[i]
    lea    40(%r10), %rbx     # flux[i+1]
    
    # Load s0 values
    vmovsd 0(%r8), %xmm0      # rho0
    vmovsd 8(%r8), %xmm1      # vx0
    vmovsd 16(%r8), %xmm2     # vy0
    vmovsd 24(%r8), %xmm3     # vz0
    vmovsd 32(%r8), %xmm4     # E0
    
    # Load s values
    vmovsd 0(%r9), %xmm5      # rho
    vmovsd 8(%r9), %xmm6      # vx
    vmovsd 16(%r9), %xmm7     # vy
    vmovsd 24(%r9), %xmm8     # vz
    vmovsd 32(%r9), %xmm9     # E
    
    # Compute U0 and Us using stack for storage
    # U0[0] = rho0
    vmovsd %xmm0, -72(%rbp)
    # U0[1] = rho0*vx0
    vmulsd %xmm1, %xmm0, %xmm1
    vmovsd %xmm1, -80(%rbp)
    # U0[2] = rho0*vy0
    vmulsd %xmm2, %xmm0, %xmm2
    vmovsd %xmm2, -88(%rbp)
    # U0[3] = rho0*vz0
    vmulsd %xmm3, %xmm0, %xmm3
    vmovsd %xmm3, -96(%rbp)
    # U0[4] = rho0*E0
    vmulsd %xmm4, %xmm0, %xmm4
    vmovsd %xmm4, -104(%rbp)
    
    # Us[0] = rho
    vmovsd %xmm5, -112(%rbp)
    # Us[1] = rho*vx
    vmulsd %xmm6, %xmm5, %xmm6
    vmovsd %xmm6, -120(%rbp)
    # Us[2] = rho*vy
    vmulsd %xmm7, %xmm5, %xmm7
    vmovsd %xmm7, -128(%rbp)
    # Us[3] = rho*vz
    vmulsd %xmm8, %xmm5, %xmm8
    vmovsd %xmm8, -136(%rbp)
    # Us[4] = rho*E
    vmulsd %xmm9, %xmm5, %xmm9
    vmovsd %xmm9, -144(%rbp)
    
    # Load constants
    movsd  -24(%rbp), %xmm14  # c1
    movsd  -32(%rbp), %xmm13  # c2
    movsd  -40(%rbp), %xmm12  # c3
    movsd  -64(%rbp), %xmm11  # dt/dx
    
    # Compute W values and store temporarily
    # W0
    movsd  0(%rbx), %xmm0     # flux[i+1][0]
    movsd  0(%r10), %xmm1     # flux[i][0]
    subsd  %xmm1, %xmm0
    mulsd  %xmm11, %xmm0
    movsd  -72(%rbp), %xmm1   # U0[0]
    mulsd  %xmm14, %xmm1      # c1*U0[0]
    movsd  -112(%rbp), %xmm2  # Us[0]
    mulsd  %xmm13, %xmm2      # c2*Us[0]
    addsd  %xmm2, %xmm1
    mulsd  %xmm12, %xmm0      # c3*flux_term
    subsd  %xmm0, %xmm1       # c1*U0 + c2*Us - c3*flux_term
    vmovsd %xmm1, -152(%rbp)  # W0
    
    # W1
    movsd  8(%rbx), %xmm0
    movsd  8(%r10), %xmm1
    subsd  %xmm1, %xmm0
    mulsd  %xmm11, %xmm0
    movsd  -80(%rbp), %xmm1   # U0[1]
    mulsd  %xmm14, %xmm1
    movsd  -120(%rbp), %xmm2  # Us[1]
    mulsd  %xmm13, %xmm2
    addsd  %xmm2, %xmm1
    mulsd  %xmm12, %xmm0
    subsd  %xmm0, %xmm1
    vmovsd %xmm1, -160(%rbp)  # W1
    
    # W2
    movsd  16(%rbx), %xmm0
    movsd  16(%r10), %xmm1
    subsd  %xmm1, %xmm0
    mulsd  %xmm11, %xmm0
    movsd  -88(%rbp), %xmm1   # U0[2]
    mulsd  %xmm14, %xmm1
    movsd  -128(%rbp), %xmm2  # Us[2]
    mulsd  %xmm13, %xmm2
    addsd  %xmm2, %xmm1
    mulsd  %xmm12, %xmm0
    subsd  %xmm0, %xmm1
    vmovsd %xmm1, -168(%rbp)  # W2
    
    # W3
    movsd  24(%rbx), %xmm0
    movsd  24(%r10), %xmm1
    subsd  %xmm1, %xmm0
    mulsd  %xmm11, %xmm0
    movsd  -96(%rbp), %xmm1   # U0[3]
    mulsd  %xmm14, %xmm1
    movsd  -136(%rbp), %xmm2  # Us[3]
    mulsd  %xmm13, %xmm2
    addsd  %xmm2, %xmm1
    mulsd  %xmm12, %xmm0
    subsd  %xmm0, %xmm1
    vmovsd %xmm1, -176(%rbp)  # W3
    
    # W4
    movsd  32(%rbx), %xmm0
    movsd  32(%r10), %xmm1
    subsd  %xmm1, %xmm0
    mulsd  %xmm11, %xmm0
    movsd  -104(%rbp), %xmm1  # U0[4]
    mulsd  %xmm14, %xmm1
    movsd  -144(%rbp), %xmm2  # Us[4]
    mulsd  %xmm13, %xmm2
    addsd  %xmm2, %xmm1
    mulsd  %xmm12, %xmm0
    subsd  %xmm0, %xmm1
    vmovsd %xmm1, -184(%rbp)  # W4
    
    # Now compute outputs
    movsd  -48(%rbp), %xmm12  # smalldens
    movsd  -56(%rbp), %xmm13  # smalle
    
    # rho' = max(W0, smalldens)
    movsd  -152(%rbp), %xmm0
    maxsd  %xmm12, %xmm0
    movsd  %xmm0, 0(%r9)      # store rho'
    movsd  %xmm0, -192(%rbp)  # save rho' for later
    
    # vx' = W1/rho'
    movsd  -160(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    movsd  %xmm1, 8(%r9)      # store vx'
    movsd  %xmm1, -200(%rbp)  # save vx'
    
    # vy' = W2/rho'
    movsd  -168(%rbp), %xmm2
    divsd  %xmm0, %xmm2
    movsd  %xmm2, 16(%r9)     # store vy'
    movsd  %xmm2, -208(%rbp)  # save vy'
    
    # vz' = W3/rho'
    movsd  -176(%rbp), %xmm3
    divsd  %xmm0, %xmm3
    movsd  %xmm3, 24(%r9)     # store vz'
    movsd  %xmm3, -216(%rbp)  # save vz'
    
    # E' = max(W4/rho', smalle)
    movsd  -184(%rbp), %xmm4
    divsd  %xmm0, %xmm4
    maxsd  %xmm13, %xmm4
    movsd  %xmm4, 32(%r9)     # store E'
    movsd  %xmm4, -224(%rbp)  # save E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd  -200(%rbp), %xmm0
    mulsd  %xmm0, %xmm0       # vx'^2
    movsd  -208(%rbp), %xmm1
    mulsd  %xmm1, %xmm1       # vy'^2
    addsd  %xmm1, %xmm0
    movsd  -216(%rbp), %xmm1
    mulsd  %xmm1, %xmm1       # vz'^2
    addsd  %xmm1, %xmm0       # sum of squares
    movsd  .Lhalf(%rip), %xmm1
    mulsd  %xmm1, %xmm0       # 0.5*sum
    movsd  -224(%rbp), %xmm1
    subsd  %xmm0, %xmm1       # E' - 0.5*sum
    maxsd  %xmm13, %xmm1      # max with smalle
    movsd  %xmm1, 40(%r9)     # store e'
    
    inc    %r11
    jmp    .Lloop
    
.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    leave
    ret

.section .rodata
.Lhalf: .double 0.5
