.text
.globl spark_rkupdate

/*
  rdi = n
  rsi = s0
  rdx = s
  rcx = flux
  xmm0 = dt
  xmm1 = dx
  xmm2 = c1
  xmm3 = c2
  [rsp+8] = c3
  [rsp+16] = smalldens
  [rsp+24] = smalle
*/

spark_rkupdate:
  push %rbp
  mov %rsp, %rbp
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  mov %rdi, %r12              /* r12 = n */
  mov %rsi, %r13              /* r13 = s0 */
  mov %rdx, %r14              /* r14 = s */
  mov %rcx, %r15              /* r15 = flux */
  
  movsd %xmm0, -8(%rbp)       /* [rbp-8] = dt */
  movsd %xmm1, -16(%rbp)      /* [rbp-16] = dx */
  movsd %xmm2, -24(%rbp)      /* [rbp-24] = c1 */
  movsd %xmm3, -32(%rbp)      /* [rbp-32] = c2 */
  
  mov 16(%rbp), %rax          /* rax = c3 */
  movsd %xmm0, %xmm4
  mulsd -8(%rbp), %xmm4       /* xmm4 = dt * dt (placeholder, need c3*dt) */
  
  movsd 8(%rbp), %xmm5        /* xmm5 = c3 */
  mulsd -8(%rbp), %xmm5       /* xmm5 = c3 * dt (theta) */
  movsd %xmm5, -40(%rbp)      /* [rbp-40] = theta */
  
  movsd 16(%rbp), %xmm6       /* xmm6 = smalldens */
  movsd 24(%rbp), %xmm7       /* xmm7 = smalle */
  
  xor %rbx, %rbx              /* rbx = loop counter i = 0 */

.loop_cells:
  cmp %r12, %rbx
  jge .done
  
  /* Extract s0[i] */
  lea 0(%r13,%rbx,8), %rax
  shl $2, %rax                /* offset = i*48 (i*6*8) */
  add %r13, %rax
  sub %r13, %rax
  mov %rbx, %rax
  imul $48, %rax
  add %r13, %rax              /* rax = &s0[6*i] */
  
  movsd 0(%rax), %xmm8        /* xmm8 = s0[6*i+0] = rho0 */
  movsd 8(%rax), %xmm9        /* xmm9 = s0[6*i+1] = vx0 */
  movsd 16(%rax), %xmm10      /* xmm10 = s0[6*i+2] = vy0 */
  movsd 24(%rax), %xmm11      /* xmm11 = s0[6*i+3] = vz0 */
  movsd 32(%rax), %xmm12      /* xmm12 = s0[6*i+4] = q0 */
  
  /* Extract s[i] */
  mov %rbx, %rax
  imul $48, %rax
  add %r14, %rax              /* rax = &s[6*i] */
  
  movsd 0(%rax), %xmm13       /* xmm13 = s[6*i+0] = rhos */
  movsd 8(%rax), %xmm14       /* xmm14 = s[6*i+1] = vxs */
  movsd 16(%rax), %xmm15      /* xmm15 = s[6*i+2] = vys */
  
  /* Form U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0) */
  movsd %xmm8, -48(%rbp)      /* [rbp-48] = rho0 */
  movsd %xmm9, %xmm0
  mulsd %xmm8, %xmm0          /* xmm0 = rho0*vx0 */
  movsd %xmm0, -56(%rbp)      /* [rbp-56] = rho0*vx0 */
  
  movsd %xmm10, %xmm0
  mulsd %xmm8, %xmm0          /* xmm0 = rho0*vy0 */
  movsd %xmm0, -64(%rbp)      /* [rbp-64] = rho0*vy0 */
  
  movsd %xmm11, %xmm0
  mulsd %xmm8, %xmm0          /* xmm0 = rho0*vz0 */
  movsd %xmm0, -72(%rbp)      /* [rbp-72] = rho0*vz0 */
  
  movsd %xmm12, %xmm0
  mulsd %xmm8, %xmm0          /* xmm0 = rho0*q0 */
  movsd %xmm0, -80(%rbp)      /* [rbp-80] = rho0*q0 */
  
  /* Form Us = (rhos, rhos*vxs, rhos*vys, rhos*vzs, rhos*qs) */
  movsd 24(%rax), %xmm0       /* xmm0 = vzs */
  movsd 32(%rax), %xmm1       /* xmm1 = qs */
  
  movsd %xmm13, -88(%rbp)     /* [rbp-88] = rhos */
  movsd %xmm14, %xmm2
  mulsd %xmm13, %xmm2         /* xmm2 = rhos*vxs */
  movsd %xmm2, -96(%rbp)      /* [rbp-96] = rhos*vxs */
  
  movsd %xmm15, %xmm2
  mulsd %xmm13, %xmm2         /* xmm2 = rhos*vys */
  movsd %xmm2, -104(%rbp)     /* [rbp-104] = rhos*vys */
  
  movsd %xmm0, %xmm2
  mulsd %xmm13, %xmm2         /* xmm2 = rhos*vzs */
  movsd %xmm2, -112(%rbp)     /* [rbp-112] = rhos*vzs */
  
  movsd %xmm1, %xmm2
  mulsd %xmm13, %xmm2         /* xmm2 = rhos*qs */
  movsd %xmm2, -120(%rbp)     /* [rbp-120] = rhos*qs */
  
  /* Get fluxes: flux[5*i] and flux[5*(i+1)] */
  mov %rbx, %rax
  imul $40, %rax
  add %r15, %rax              /* rax = &flux[5*i] */
  
  movsd 0(%rax), %xmm2        /* xmm2 = flux[5*i+0] */
  movsd 8(%rax), %xmm3        /* xmm3 = flux[5*i+1] */
  movsd 16(%rax), %xmm4       /* xmm4 = flux[5*i+2] */
  movsd 24(%rax), %xmm5       /* xmm5 = flux[5*i+3] */
  movsd 32(%rax), %xmm9       /* xmm9 = flux[5*i+4] */
  
  mov 40(%rax), %xmm10        /* Need to read flux[5*(i+1)] */
  movsd 40(%rax), %xmm10      /* xmm10 = flux[5*(i+1)+0] */
  movsd 48(%rax), %xmm11      /* xmm11 = flux[5*(i+1)+1] */
  movsd 56(%rax), %xmm12      /* xmm12 = flux[5*(i+1)+2] */
  movsd 64(%rax), %xmm13      /* xmm13 = flux[5*(i+1)+3] */
  movsd 72(%rax), %xmm14      /* xmm14 = flux[5*(i+1)+4] */
  
  /* Compute (DF)_w = ((F^+)_w - (F^-)_w) / dx */
  movsd -16(%rbp), %xmm15     /* xmm15 = 1/dx */
  mov $1, %eax
  cvtsi2sd %eax, %xmm0
  divsd -16(%rbp), %xmm0      /* xmm0 = 1/dx */
  
  /* DF mass */
  subsd %xmm2, %xmm10
  mulsd %xmm0, %xmm10         /* xmm10 = (DF)_mass */
  movsd %xmm10, -128(%rbp)
  
  /* DF x-momentum */
  subsd %xmm3, %xmm11
  mulsd %xmm0, %xmm11
  movsd %xmm11, -136(%rbp)
  
  /* DF y-momentum */
  subsd %xmm4, %xmm12
  mulsd %xmm0, %xmm12
  movsd %xmm12, -144(%rbp)
  
  /* DF z-momentum */
  subsd %xmm5, %xmm13
  mulsd %xmm0, %xmm13
  movsd %xmm13, -152(%rbp)
  
  /* DF energy */
  subsd %xmm9, %xmm14
  mulsd %xmm0, %xmm14
  movsd %xmm14, -160(%rbp)
  
  /* Compute U = a*U0 + b*Us - theta*DF */
  movsd -24(%rbp), %xmm1      /* xmm1 = a = c1 */
  movsd -32(%rbp), %xmm2      /* xmm2 = b = c2 */
  movsd -40(%rbp), %xmm3      /* xmm3 = theta */
  
  /* rho~ = a*rho0 + b*rhos - theta*(DF)_mass */
  movsd -48(%rbp), %xmm4      /* xmm4 = rho0 */
  movsd %xmm4, %xmm5
  mulsd %xmm1, %xmm5          /* xmm5 = a*rho0 */
  
  movsd -88(%rbp), %xmm4      /* xmm4 = rhos */
  movsd %xmm4, %xmm6
  mulsd %xmm2, %xmm6          /* xmm6 = b*rhos */
  addsd %xmm6, %xmm5          /* xmm5 = a*rho0 + b*rhos */
  
  movsd -128(%rbp), %xmm4     /* xmm4 = (DF)_mass */
  movsd %xmm4, %xmm6
  mulsd %xmm3, %xmm6          /* xmm6 = theta*(DF)_mass */
  subsd %xmm6, %xmm5          /* xmm5 = rho~ */
  movsd %xmm5, -168(%rbp)     /* [rbp-168] = rho~ */
  
  /* m~_x = a*(rho0*vx0) + b*(rhos*vxs) - theta*(DF)_x-mom */
  movsd -56(%rbp), %xmm4      /* xmm4 = rho0*vx0 */
  movsd %xmm4, %xmm5
  mulsd %xmm1, %xmm5          /* xmm5 = a*(rho0*vx0) */
  
  movsd -96(%rbp), %xmm4      /* xmm4 = rhos*vxs */
  movsd %xmm4, %xmm6
  mulsd %xmm2, %xmm6          /* xmm6 = b*(rhos*vxs) */
  addsd %xmm6, %xmm5
  
  movsd -136(%rbp), %xmm4     /* xmm4 = (DF)_x-mom */
  movsd %xmm4, %xmm6
  mulsd %xmm3, %xmm6
  subsd %xmm6, %xmm5          /* xmm5 = m~_x */
  movsd %xmm5, -176(%rbp)
  
  /* m~_y */
  movsd -64(%rbp), %xmm4
  movsd %xmm4, %xmm5
  mulsd %xmm1, %xmm5
  
  movsd -104(%rbp), %xmm4
  movsd %xmm4, %xmm6
  mulsd %xmm2, %xmm6
  addsd %xmm6, %xmm5
  
  movsd -144(%rbp), %xmm4
  movsd %xmm4, %xmm6
  mulsd %xmm3, %xmm6
  subsd %xmm6, %xmm5
  movsd %xmm5, -184(%rbp)
  
  /* m~_z */
  movsd -72(%rbp), %xmm4
  movsd %xmm4, %xmm5
  mulsd %xmm1, %xmm5
  
  movsd -112(%rbp), %xmm4
  movsd %xmm4, %xmm6
  mulsd %xmm2, %xmm6
  addsd %xmm6, %xmm5
  
  movsd -152(%rbp), %xmm4
  movsd %xmm4, %xmm6
  mulsd %xmm3, %xmm6
  subsd %xmm6, %xmm5
  movsd %xmm5, -192(%rbp)
  
  /* E~ = a*(rho0*q0) + b*(rhos*qs) - theta*(DF)_energy */
  movsd -80(%rbp), %xmm4
  movsd %xmm4, %xmm5
  mulsd %xmm1, %xmm5
  
  movsd -120(%rbp), %xmm4
  movsd %xmm4, %xmm6
  mulsd %xmm2, %xmm6
  addsd %xmm6, %xmm5
  
  movsd -160(%rbp), %xmm4
  movsd %xmm4, %xmm6
  mulsd %xmm3, %xmm6
  subsd %xmm6, %xmm5
  movsd %xmm5, -200(%rbp)
  
  /* rho+ = max(rho~, smalldens) */
  movsd -168(%rbp), %xmm4     /* xmm4 = rho~ */
  movsd -24(%rbp), %xmm5      /* Need smalldens from arguments */
  /* smalldens is at [rbp+16] per calling convention */
  movsd 16(%rbp), %xmm5       /* Actually need to get from right place */
  /* Looking back: smalldens passed at [rsp+16] before push */
  /* After pushes, it's at [rbp+8*5+16] = [rbp+40] */
  movsd 40(%rbp), %xmm5       /* xmm5 = smalldens */
  
  maxsd %xmm5, %xmm4          /* xmm4 = max(rho~, smalldens) */
  movsd %xmm4, -208(%rbp)     /* [rbp-208] = rho+ */
  
  /* u+ = m~ / rho+ */
  movsd -176(%rbp), %xmm5     /* xmm5 = m~_x */
  divsd %xmm4, %xmm5          /* xmm5 = u+_x */
  movsd %xmm5, -216(%rbp)
  
  movsd -184(%rbp), %xmm5     /* xmm5 = m~_y */
  divsd %xmm4, %xmm5          /* xmm5 = u+_y */
  movsd %xmm5, -224(%rbp)
  
  movsd -192(%rbp), %xmm5     /* xmm5 = m~_z */
  divsd %xmm4, %xmm5          /* xmm5 = u+_z */
  movsd %xmm5, -232(%rbp)
  
  /* q+ = max(smalle, E~ / rho+) */
  movsd -200(%rbp), %xmm5     /* xmm5 = E~ */
  movsd -208(%rbp), %xmm6     /* xmm6 = rho+ */
  divsd %xmm6, %xmm5          /* xmm5 = E~/rho+ */
  movsd 48(%rbp), %xmm6       /* xmm6 = smalle */
  maxsd %xmm6, %xmm5          /* xmm5 = q+ */
  movsd %xmm5, -240(%rbp)
  
  /* k+ = (1/2)|u+|^2 */
  movsd -216(%rbp), %xmm5     /* xmm5 = u+_x */
  movsd %xmm5, %xmm6
  mulsd %xmm5, %xmm6          /* xmm6 = (u+_x)^2 */
  
  movsd -224(%rbp), %xmm5     /* xmm5 = u+_y */
  movsd %xmm5, %xmm7
  mulsd %xmm5, %xmm7          /* xmm7 = (u+_y)^2 */
  addsd %xmm7, %xmm6          /* xmm6 += (u+_y)^2 */
  
  movsd -232(%rbp), %xmm5     /* xmm5 = u+_z */
  movsd %xmm5, %xmm7
  mulsd %xmm5, %xmm7          /* xmm7 = (u+_z)^2 */
  addsd %xmm7, %xmm6          /* xmm6 = |u+|^2 */
  
  mov $2, %eax
  cvtsi2sd %eax, %xmm5
  divsd %xmm5, %xmm6          /* xmm6 = (1/2)|u+|^2 */
  movsd %xmm6, -248(%rbp)
  
  /* e+ = max(smalle, q+ - k+) */
  movsd -240(%rbp), %xmm5     /* xmm5 = q+ */
  movsd -248(%rbp), %xmm6     /* xmm6 = k+ */
  subsd %xmm6, %xmm5          /* xmm5 = q+ - k+ */
  movsd 48(%rbp), %xmm6       /* xmm6 = smalle */
  maxsd %xmm6, %xmm5          /* xmm5 = e+ */
  movsd %xmm5, -256(%rbp)
  
  /* Write back to s[i] */
  mov %rbx, %rax
  imul $48, %rax
  add %r14, %rax              /* rax = &s[6*i] */
  
  movsd -208(%rbp), %xmm0     /* xmm0 = rho+ */
  movsd %xmm0, 0(%rax)
  
  movsd -216(%rbp), %xmm0     /* xmm0 = u+_x */
  movsd %xmm0, 8(%rax)
  
  movsd -224(%rbp), %xmm0     /* xmm0 = u+_y */
  movsd %xmm0, 16(%rax)
  
  movsd -232(%rbp), %xmm0     /* xmm0 = u+_z */
  movsd %xmm0, 24(%rax)
  
  movsd -240(%rbp), %xmm0     /* xmm0 = q+ */
  movsd %xmm0, 32(%rax)
  
  movsd -256(%rbp), %xmm0     /* xmm0 = e+ */
  movsd %xmm0, 40(%rax)
  
  inc %rbx
  jmp .loop_cells

.done:
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  pop %rbp
  ret
