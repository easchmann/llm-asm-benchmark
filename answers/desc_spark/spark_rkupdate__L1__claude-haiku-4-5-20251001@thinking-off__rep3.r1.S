.data
.align 8
half_const: .double 0.5

.globl spark_rkupdate
.type spark_rkupdate, @function

spark_rkupdate:
  push %rbp
  mov %rsp, %rbp
  sub $96, %rsp          # local space for W[0..4], rho', and temporaries
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  # rdi=n, rsi=s0, rdx=s, rcx=flux
  # xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
  
  # Save constants to stack
  movsd %xmm0, -8(%rbp)   # dt
  movsd %xmm1, -16(%rbp)  # dx
  movsd %xmm2, -24(%rbp)  # c1
  movsd %xmm3, -32(%rbp)  # c2
  movsd %xmm4, -40(%rbp)  # c3
  movsd %xmm5, -48(%rbp)  # smalldens
  movsd %xmm6, -56(%rbp)  # smalle
  
  # Compute c3*(dt/dx)
  movsd -8(%rbp), %xmm0
  divsd -16(%rbp), %xmm0
  mulsd -40(%rbp), %xmm0
  movsd %xmm0, -64(%rbp)  # c3*(dt/dx)
  
  xor %r8, %r8           # i = 0
  
.loop_cells:
  cmp %r8, %rdi
  jge .end_loop
  
  # Compute offsets
  mov %r8, %r9
  imul $48, %r9          # 6*8 = 48 (cell offset for s0, s)
  mov %r8, %r10
  imul $40, %r10         # 5*8 = 40 (flux offset for face i)
  
  # Load s0[i]
  movsd (%rsi, %r9), %xmm7        # rho0
  movsd 8(%rsi, %r9), %xmm8       # vx0
  movsd 16(%rsi, %r9), %xmm9      # vy0
  movsd 24(%rsi, %r9), %xmm10     # vz0
  movsd 32(%rsi, %r9), %xmm11     # E0
  
  # Load s[i]
  movsd (%rdx, %r9), %xmm12       # rho
  movsd 8(%rdx, %r9), %xmm13      # vx
  movsd 16(%rdx, %r9), %xmm14     # vy
  movsd 24(%rdx, %r9), %xmm15     # vz
  movsd 32(%rdx, %r9), %xmm0      # E (temp use xmm0)
  
  # W[0] = c1*rho0 + c2*rho - c3*(dt/dx)*(flux[i+1][0] - flux[i][0])
  movapd %xmm7, %xmm1
  mulsd -24(%rbp), %xmm1         # c1*rho0
  
  movapd %xmm12, %xmm2
  mulsd -32(%rbp), %xmm2         # c2*rho
  
  addsd %xmm2, %xmm1
  
  movsd (%rcx, %r10), %xmm2      # flux[i][0]
  mov %r8, %r11
  add $1, %r11
  imul $40, %r11
  movsd (%rcx, %r11), %xmm3      # flux[i+1][0]
  
  subsd %xmm2, %xmm3
  mulsd -64(%rbp), %xmm3
  subsd %xmm3, %xmm1
  
  movsd %xmm1, -72(%rbp)         # W[0]
  
  # W[1] = c1*(rho0*vx0) + c2*(rho*vx) - c3*(dt/dx)*(flux[i+1][1] - flux[i][1])
  movapd %xmm7, %xmm1
  mulsd %xmm8, %xmm1
  mulsd -24(%rbp), %xmm1         # c1*rho0*vx0
  
  movapd %xmm12, %xmm2
  mulsd %xmm13, %xmm2
  mulsd -32(%rbp), %xmm2         # c2*rho*vx
  
  addsd %xmm2, %xmm1
  
  movsd 8(%rcx, %r10), %xmm2     # flux[i][1]
  movsd 8(%rcx, %r11), %xmm3     # flux[i+1][1]
  
  subsd %xmm2, %xmm3
  mulsd -64(%rbp), %xmm3
  subsd %xmm3, %xmm1
  
  movsd %xmm1, -80(%rbp)         # W[1]
  
  # W[2] = c1*(rho0*vy0) + c2*(rho*vy) - c3*(dt/dx)*(flux[i+1][2] - flux[i][2])
  movapd %xmm7, %xmm1
  mulsd %xmm9, %xmm1
  mulsd -24(%rbp), %xmm1
  
  movapd %xmm12, %xmm2
  mulsd %xmm14, %xmm2
  mulsd -32(%rbp), %xmm2
  
  addsd %xmm2, %xmm1
  
  movsd 16(%rcx, %r10), %xmm2
  movsd 16(%rcx, %r11), %xmm3
  
  subsd %xmm2, %xmm3
  mulsd -64(%rbp), %xmm3
  subsd %xmm3, %xmm1
  
  movsd %xmm1, -88(%rbp)         # W[2]
  
  # W[3] = c1*(rho0*vz0) + c2*(rho*vz) - c3*(dt/dx)*(flux[i+1][3] - flux[i][3])
  movapd %xmm7, %xmm1
  mulsd %xmm10, %xmm1
  mulsd -24(%rbp), %xmm1
  
  movapd %xmm12, %xmm2
  mulsd %xmm15, %xmm2
  mulsd -32(%rbp), %xmm2
  
  addsd %xmm2, %xmm1
  
  movsd 24(%rcx, %r10), %xmm2
  movsd 24(%rcx, %r11), %xmm3
  
  subsd %xmm2, %xmm3
  mulsd -64(%rbp), %xmm3
  subsd %xmm3, %xmm1
  
  movsd %xmm1, -96(%rbp)         # W[3]
  
  # W[4] = c1*(rho0*E0) + c2*(rho*E) - c3*(dt/dx)*(flux[i+1][4] - flux[i][4])
  movapd %xmm7, %xmm1
  mulsd %xmm11, %xmm1
  mulsd -24(%rbp), %xmm1
  
  movapd %xmm12, %xmm2
  mulsd %xmm0, %xmm2             # xmm0 still has E from s[i]
  mulsd -32(%rbp), %xmm2
  
  addsd %xmm2, %xmm1
  
  movsd 32(%rcx, %r10), %xmm2
  movsd 32(%rcx, %r11), %xmm3
  
  subsd %xmm2, %xmm3
  mulsd -64(%rbp), %xmm3
  subsd %xmm3, %xmm1
  
  # Now compute final values from W[0..4]
  movsd -72(%rbp), %xmm1         # W[0]
  movsd -48(%rbp), %xmm2         # smalldens
  
  # rho' = max(W[0], smalldens)
  maxsd %xmm2, %xmm1
  movsd %xmm1, -72(%rbp)         # rho'
  
  # vx' = W[1] / rho'
  movsd -80(%rbp), %xmm2
  divsd %xmm1, %xmm2
  movsd %xmm2, -80(%rbp)         # vx'
  
  # vy' = W[2] / rho'
  movsd -88(%rbp), %xmm2
  movsd -72(%rbp), %xmm3
  divsd %xmm3, %xmm2
  movsd %xmm2, -88(%rbp)         # vy'
  
  # vz' = W[3] / rho'
  movsd -96(%rbp), %xmm2
  movsd -72(%rbp), %xmm3
  divsd %xmm3, %xmm2
  movsd %xmm2, -96(%rbp)         # vz'
  
  # E' = max(W[4] / rho', smalle)
  movsd -72(%rbp), %xmm2         # rho'
  movsd -64(%rbp), %xmm1         # W[4] - need to reload
  divsd %xmm2, %xmm1             # W[4] / rho'
  movsd -56(%rbp), %xmm2         # smalle
  maxsd %xmm2, %xmm1
  movsd %xmm1, -64(%rbp)         # E'
  
  # e' = E' - 0.5*(vx'^2 + vy'^2 + vz'^2)
  movsd -80(%rbp), %xmm2         # vx'
  mulsd %xmm2, %xmm2             # vx'^2
  
  movsd -88(%rbp), %xmm3         # vy'
  mulsd %xmm3, %xmm3             # vy'^2
  addsd %xmm3, %xmm2
  
  movsd -96(%rbp), %xmm3         # vz'
  mulsd %xmm3, %xmm3             # vz'^2
  addsd %xmm3, %xmm2
  
  movsd half_const(%rip), %xmm3
  mulsd %xmm3, %xmm2             # 0.5*(vx'^2 + vy'^2 + vz'^2)
  
  movsd -64(%rbp), %xmm3         # E'
  subsd %xmm2, %xmm3             # E' - 0.5*(...)
  
  movsd -56(%rbp), %xmm2         # smalle
  maxsd %xmm2, %xmm3             # max(..., smalle)
  
  # Store results to s[i]
  movsd -72(%rbp), %xmm0         # rho'
  movsd %xmm0, (%rdx, %r9)
  
  movsd -80(%rbp), %xmm0         # vx'
  movsd %xmm0, 8(%rdx, %r9)
  
  movsd -88(%rbp), %xmm0         # vy'
  movsd %xmm0, 16(%rdx, %r9)
  
  movsd -96(%rbp), %xmm0         # vz'
  movsd %xmm0, 24(%rdx, %r9)
  
  movsd -64(%rbp), %xmm0         # E'
  movsd %xmm0, 32(%rdx, %r9)
  
  movsd %xmm3, 40(%rdx, %r9)     # e'
  
  inc %r8
  jmp .loop_cells
  
.end_loop:
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  add $96, %rsp
  pop %rbp
  ret
