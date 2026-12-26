.globl spark_rkupdate
.type spark_rkupdate, @function

spark_rkupdate:
  push %rbp
  mov %rsp, %rbp
  sub $128, %rsp
  push %rbx
  push %r12
  push %r13
  push %r14
  
  # Arguments:
  # rdi=n, rsi=s0, rdx=s, rcx=flux
  # xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
  
  # Save arguments to stack
  movsd %xmm0, -8(%rbp)    # dt
  movsd %xmm1, -16(%rbp)   # dx
  movsd %xmm2, -24(%rbp)   # c1
  movsd %xmm3, -32(%rbp)   # c2
  movsd %xmm4, -40(%rbp)   # c3
  movsd %xmm5, -48(%rbp)   # smalldens
  movsd %xmm6, -56(%rbp)   # smalle
  
  # Compute c3*(dt/dx) and store
  movsd %xmm0, %xmm7       # dt
  divsd %xmm1, %xmm7       # dt/dx
  mulsd %xmm4, %xmm7       # c3*(dt/dx)
  movsd %xmm7, -64(%rbp)   # c3*(dt/dx)
  
  # 0.5 constant
  mov $0x3fe0000000000000, %rax   # 0.5 as double
  movq %rax, -72(%rbp)
  
  xor %r8, %r8             # i = 0
  
.loop_cells:
  cmp %r8, %rdi
  jge .end_loop
  
  # Compute offsets
  mov %r8, %r9
  imul $48, %r9            # 6*8 = 48 (cell offset for s0, s)
  mov %r8, %r10
  imul $40, %r10           # 5*8 = 40 (flux offset for face i)
  
  # Load s0[i]: rho0, vx0, vy0, vz0, E0
  movsd (%rsi, %r9), %xmm7        # rho0
  movsd 8(%rsi, %r9), %xmm8       # vx0
  movsd 16(%rsi, %r9), %xmm9      # vy0
  movsd 24(%rsi, %r9), %xmm10     # vz0
  movsd 32(%rsi, %r9), %xmm11     # E0
  
  # Load s[i]: rho, vx, vy, vz, E
  movsd (%rdx, %r9), %xmm12       # rho
  movsd 8(%rdx, %r9), %xmm13      # vx
  movsd 16(%rdx, %r9), %xmm14     # vy
  movsd 24(%rdx, %r9), %xmm15     # vz
  movsd 32(%rdx, %r9), %xmm0      # E
  movsd %xmm0, -80(%rbp)          # save E to stack
  
  # Calculate face index for i+1
  mov %r8, %r11
  add $1, %r11
  imul $40, %r11           # offset for face i+1
  
  # W[0] = c1*rho0 + c2*rho - c3*(dt/dx)*(flux[i+1][0] - flux[i][0])
  movsd %xmm7, %xmm0
  mulsd -24(%rbp), %xmm0          # c1*rho0
  
  movsd %xmm12, %xmm1
  mulsd -32(%rbp), %xmm1          # c2*rho
  addsd %xmm1, %xmm0
  
  movsd (%rcx, %r10), %xmm1       # flux[i][0]
  movsd (%rcx, %r11), %xmm2       # flux[i+1][0]
  subsd %xmm1, %xmm2
  mulsd -64(%rbp), %xmm2          # c3*(dt/dx) * delta_flux
  subsd %xmm2, %xmm0
  movsd %xmm0, -88(%rbp)          # W[0]
  
  # W[1] = c1*(rho0*vx0) + c2*(rho*vx) - c3*(dt/dx)*(flux[i+1][1] - flux[i][1])
  movsd %xmm7, %xmm0
  mulsd %xmm8, %xmm0              # rho0*vx0
  mulsd -24(%rbp), %xmm0          # c1*...
  
  movsd %xmm12, %xmm1
  mulsd %xmm13, %xmm1             # rho*vx
  mulsd -32(%rbp), %xmm1          # c2*...
  addsd %xmm1, %xmm0
  
  movsd 8(%rcx, %r10), %xmm1
  movsd 8(%rcx, %r11), %xmm2
  subsd %xmm1, %xmm2
  mulsd -64(%rbp), %xmm2
  subsd %xmm2, %xmm0
  movsd %xmm0, -96(%rbp)          # W[1]
  
  # W[2] = c1*(rho0*vy0) + c2*(rho*vy) - c3*(dt/dx)*(flux[i+1][2] - flux[i][2])
  movsd %xmm7, %xmm0
  mulsd %xmm9, %xmm0
  mulsd -24(%rbp), %xmm0
  
  movsd %xmm12, %xmm1
  mulsd %xmm14, %xmm1
  mulsd -32(%rbp), %xmm1
  addsd %xmm1, %xmm0
  
  movsd 16(%rcx, %r10), %xmm1
  movsd 16(%rcx, %r11), %xmm2
  subsd %xmm1, %xmm2
  mulsd -64(%rbp), %xmm2
  subsd %xmm2, %xmm0
  movsd %xmm0, -104(%rbp)         # W[2]
  
  # W[3] = c1*(rho0*vz0) + c2*(rho*vz) - c3*(dt/dx)*(flux[i+1][3] - flux[i][3])
  movsd %xmm7, %xmm0
  mulsd %xmm10, %xmm0
  mulsd -24(%rbp), %xmm0
  
  movsd %xmm12, %xmm1
  mulsd %xmm15, %xmm1
  mulsd -32(%rbp), %xmm1
  addsd %xmm1, %xmm0
  
  movsd 24(%rcx, %r10), %xmm1
  movsd 24(%rcx, %r11), %xmm2
  subsd %xmm1, %xmm2
  mulsd -64(%rbp), %xmm2
  subsd %xmm2, %xmm0
  movsd %xmm0, -112(%rbp)         # W[3]
  
  # W[4] = c1*(rho0*E0) + c2*(rho*E) - c3*(dt/dx)*(flux[i+1][4] - flux[i][4])
  movsd %xmm7, %xmm0
  mulsd %xmm11, %xmm0
  mulsd -24(%rbp), %xmm0
  
  movsd %xmm12, %xmm1
  movsd -80(%rbp), %xmm2          # E from s[i]
  mulsd %xmm2, %xmm1
  mulsd -32(%rbp), %xmm1
  addsd %xmm1, %xmm0
  
  movsd 32(%rcx, %r10), %xmm1
  movsd 32(%rcx, %r11), %xmm2
  subsd %xmm1, %xmm2
  mulsd -64(%rbp), %xmm2
  subsd %xmm2, %xmm0
  movsd %xmm0, -120(%rbp)         # W[4]
  
  # rho' = max(W[0], smalldens)
  movsd -88(%rbp), %xmm0          # W[0]
  movsd -48(%rbp), %xmm1          # smalldens
  maxsd %xmm1, %xmm0
  movsd %xmm0, -88(%rbp)          # rho'
  
  # vx' = W[1] / rho'
  movsd -96(%rbp), %xmm1          # W[1]
  divsd %xmm0, %xmm1
  movsd %xmm1, -96(%rbp)          # vx'
  
  # vy' = W[2] / rho'
  movsd -104(%rbp), %xmm1         # W[2]
  divsd %xmm0, %xmm1
  movsd %xmm1, -104(%rbp)         # vy'
  
  # vz' = W[3] / rho'
  movsd -112(%rbp), %xmm1         # W[3]
  divsd %xmm0, %xmm1
  movsd %xmm1, -112(%rbp)         # vz'
  
  # E' = max(W[4] / rho', smalle)
  movsd -120(%rbp), %xmm1         # W[4]
  divsd %xmm0, %xmm1
  movsd -56(%rbp), %xmm2          # smalle
  maxsd %xmm2, %xmm1
  movsd %xmm1, -120(%rbp)         # E'
  
  # e' = E' - 0.5*(vx'^2 + vy'^2 + vz'^2)
  movsd -96(%rbp), %xmm1          # vx'
  mulsd %xmm1, %xmm1              # vx'^2
  
  movsd -104(%rbp), %xmm2         # vy'
  mulsd %xmm2, %xmm2              # vy'^2
  addsd %xmm2, %xmm1
  
  movsd -112(%rbp), %xmm2         # vz'
  mulsd %xmm2, %xmm2              # vz'^2
  addsd %xmm2, %xmm1
  
  movsd -72(%rbp), %xmm2          # 0.5
  mulsd %xmm2, %xmm1              # 0.5*(vx'^2 + vy'^2 + vz'^2)
  
  movsd -120(%rbp), %xmm2         # E'
  subsd %xmm1, %xmm2              # E' - 0.5*(...)
  
  movsd -56(%rbp), %xmm1          # smalle
  maxsd %xmm1, %xmm2              # max(..., smalle) = e'
  movsd %xmm2, -128(%rbp)         # e'
  
  # Store results to s[i]
  movsd -88(%rbp), %xmm0          # rho'
  movsd %xmm0, (%rdx, %r9)
  
  movsd -96(%rbp), %xmm0          # vx'
  movsd %xmm0, 8(%rdx, %r9)
  
  movsd -104(%rbp), %xmm0         # vy'
  movsd %xmm0, 16(%rdx, %r9)
  
  movsd -112(%rbp), %xmm0         # vz'
  movsd %xmm0, 24(%rdx, %r9)
  
  movsd -120(%rbp), %xmm0         # E'
  movsd %xmm0, 32(%rdx, %r9)
  
  movsd -128(%rbp), %xmm0         # e'
  movsd %xmm0, 40(%rdx, %r9)
  
  inc %r8
  jmp .loop_cells
  
.end_loop:
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  add $128, %rsp
  pop %rbp
  ret
