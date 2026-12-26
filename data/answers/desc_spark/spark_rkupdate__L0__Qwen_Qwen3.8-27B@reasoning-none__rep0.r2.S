	.text
	.globl spark_rkupdate
	.p2align 4
spark_rkupdate:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %r15
	pushq   %r14
	pushq   %r13
	pushq   %r12
	pushq   %r11
	pushq   %r10
	pushq   %rbx
	subq    $320, %rsp

	# rdi: n
	# rsi: s0
	# rdx: s
	# rcx: flux
	# xmm0: dt
	# xmm1: dx
	# xmm2: c1
	# xmm3: c2
	# xmm4: c3
	# xmm5: smalldens
	# xmm6: smalle

	# Save scalar floating point arguments
	movsd   %xmm0, -8(%rbp)     # dt
	movsd   %xmm1, -16(%rbp)    # dx
	movsd   %xmm2, -24(%rbp)    # c1
	movsd   %xmm3, -32(%rbp)    # c2
	movsd   %xmm4, -40(%rbp)    # c3
	movsd   %xmm5, -48(%rbp)    # smalldens
	movsd   %xmm6, -56(%rbp)    # smalle

	# Compute r = dt/dx
	movsd   -8(%rbp), %xmm0     # dt
	movsd   -16(%rbp), %xmm1    # dx
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -64(%rbp)    # r

	movq    %rdi, %r12          # n
	movq    %rsi, %r13          # s0
	movq    %rdx, %r14          # s
	movq    %rcx, %r15          # flux
	movq    $0, %r8

	# Store 0.5 constant
	movq    $0x3FE0000000000000, -320(%rbp)

.LLoop:
	cmpq    %r8, %r12
	jge     .LDone

	# Compute pointers: a = s0 + 6*i, b = s + 6*i, fl = flux + 5*i, fr = flux + 5*(i+1)
	movq    %r8, %rax
	leaq    (%rax,%rax,2), %rax    # 3*i
	shlq    $1, %rax               # 6*i
	addq    %r13, %rax             # a = s0 + 6*i

	movq    %r8, %rbx
	leaq    (%rbx,%rbx,2), %rbx    # 3*i
	shlq    $1, %rbx               # 6*i
	addq    %r14, %rbx             # b = s + 6*i

	movq    %r8, %r10
	leaq    (%r10,%r10,2), %r10    # 3*i
	addq    %r10, %r10             # 5*i
	addq    %r15, %r10             # fl = flux + 5*i

	leaq    5(%r10), %r11          # fl + 5 = flux + 5*(i+1) = fr

	# Load a[0..5]
	movsd   0(%rax), %xmm0         # a[DENS]
	movsd   8(%rax), %xmm1         # a[VELX]
	movsd   16(%rax), %xmm2        # a[VELY]
	movsd   24(%rax), %xmm3        # a[VELZ]
	movsd   32(%rax), %xmm4        # a[ENER]

	# Compute u0[0..4] = { a[DENS], a[DENS]*a[VELX], ..., a[DENS]*a[ENER] }
	movsd   %xmm0, %xmm5
	mulsd   %xmm1, %xmm5           # u0[1] = a[DENS]*a[VELX]
	movsd   %xmm0, %xmm6
	mulsd   %xmm2, %xmm6           # u0[2] = a[DENS]*a[VELY]
	movsd   %xmm0, %xmm7
	mulsd   %xmm3, %xmm7           # u0[3] = a[DENS]*a[VELZ]
	movsd   %xmm0, %xmm0
	mulsd   %xmm4, %xmm0           # u0[4] = a[DENS]*a[ENER]

	# Save u0 values to stack temporarily
	movsd   %xmm0, -72(%rbp)       # u0[4]
	movsd   %xmm7, -80(%rbp)       # u0[3]
	movsd   %xmm6, -88(%rbp)       # u0[2]
	movsd   %xmm5, -96(%rbp)       # u0[1]
	movsd   %xmm1, -104(%rbp)      # actually need a[DENS] for u0[0]

	# Wait, I need a[DENS] for u0[0]. Let me reorganize.
	# Let me redo this more carefully.

	# Reload a[DENS]
	movsd   0(%rax), %xmm0         # a[DENS]
	movsd   8(%rax), %xmm1         # a[VELX]
	movsd   16(%rax), %xmm2        # a[VELY]
	movsd   24(%rax), %xmm3        # a[VELZ]
	movsd   32(%rax), %xmm4        # a[ENER]

	# u0[0] = a[DENS]
	movsd   %xmm0, -72(%rbp)

	# u0[1] = a[DENS] * a[VELX]
	movsd   %xmm0, %xmm5
	mulsd   %xmm1, %xmm5
	movsd   %xmm5, -80(%rbp)

	# u0[2] = a[DENS] * a[VELY]
	movsd   %xmm0, %xmm5
	mulsd   %xmm2, %xmm5
	movsd   %xmm5, -88(%rbp)

	# u0[3] = a[DENS] * a[VELZ]
	movsd   %xmm0, %xmm5
	mulsd   %xmm3, %xmm5
	movsd   %xmm5, -96(%rbp)

	# u0[4] = a[DENS] * a[ENER]
	movsd   %xmm0, %xmm5
	mulsd   %xmm4, %xmm5
	movsd   %xmm5, -104(%rbp)

	# Load b[0..5]
	movsd   0(%rbx), %xmm0         # b[DENS]
	movsd   8(%rbx), %xmm1         # b[VELX]
	movsd   16(%rbx), %xmm2        # b[VELY]
	movsd   24(%rbx), %xmm3        # b[VELZ]
	movsd   32(%rbx), %xmm4        # b[ENER]

	# us[0] = b[DENS]
	movsd   %xmm0, -112(%rbp)

	# us[1] = b[DENS] * b[VELX]
	movsd   %xmm0, %xmm5
	mulsd   %xmm1, %xmm5
	movsd   %xmm5, -120(%rbp)

	# us[2] = b[DENS] * b[VELY]
	movsd   %xmm0, %xmm5
	mulsd   %xmm2, %xmm5
	movsd   %xmm5, -128(%rbp)

	# us[3] = b[DENS] * b[VELZ]
	movsd   %xmm0, %xmm5
	mulsd   %xmm3, %xmm5
	movsd   %xmm5, -136(%rbp)

	# us[4] = b[DENS] * b[ENER]
	movsd   %xmm0, %xmm5
	mulsd   %xmm4, %xmm5
	movsd   %xmm5, -144(%rbp)

	# Load fl[0..4]
	movsd   0(%r10), %xmm0
	movsd   8(%r10), %xmm1
	movsd   16(%r10), %xmm2
	movsd   24(%r10), %xmm3
	movsd   32(%r10), %xmm4

	# Load fr[0..4]
	movsd   0(%r11), %xmm5
	movsd   8(%r11), %xmm6
	movsd   16(%r11), %xmm7
	movsd   24(%r11), %xmm0
	movsd   32(%r11), %xmm1

	# Now compute u[v] for v=0..4
	# u[v] = c1*u0[v] + c2*us[v] + c3*(-r*(fr[v]-fl[v]))
	# = c1*u0[v] + c2*us[v] - c3*r*(fr[v]-fl[v])

	# For v=0:
	movsd   -72(%rbp), %xmm2       # u0[0]
	movsd   -24(%rbp), %xmm3       # c1
	mulsd   %xmm3, %xmm2
	movsd   -112(%rbp), %xmm4      # us[0]
	movsd   -32(%rbp), %xmm5       # c2
	mulsd   %xmm5, %xmm4
	addsd   %xmm4, %xmm2
	movsd   0(%r11), %xmm6         # fr[0]
	subsd   %xmm0, %xmm6           # fr[0] - fl[0]  (xmm0 was loaded earlier? No, xmm0 was b[ENER])
	# I need fl[0] and fr[0]. Let me reload.
	movsd   0(%r10), %xmm7         # fl[0]
	subsd   %xmm7, %xmm6           # fr[0] - fl[0]
	movsd   -64(%rbp), %xmm7      # r
	mulsd   %xmm7, %xmm6           # r*(fr[0]-fl[0])
	movsd   -40(%rbp), %xmm7      # c3
	mulsd   %xmm7, %xmm6           # c3*r*(fr[0]-fl[0])
	subsd   %xmm6, %xmm2           # u[0]
	movsd   %xmm2, -152(%rbp)

	# For v=1:
	movsd   -80(%rbp), %xmm2       # u0[1]
	movsd   -24(%rbp), %xmm3       # c1
	mulsd   %xmm3, %xmm2
	movsd   -120(%rbp), %xmm4      # us[1]
	movsd   -32(%rbp), %xmm5       # c2
	mulsd   %xmm5, %xmm4
	addsd   %xmm4, %xmm2
	movsd   8(%r11), %xmm6         # fr[1]
	movsd   8(%r10), %xmm7         # fl[1]
	subsd   %xmm7, %xmm6           # fr[1] - fl[1]
	movsd   -64(%rbp), %xmm7      # r
	mulsd   %xmm7, %xmm6           # r*(fr[1]-fl[1])
	movsd   -40(%rbp), %xmm7      # c3
	mulsd   %xmm7, %xmm6           # c3*r*(fr[1]-fl[1])
	subsd   %xmm6, %xmm2           # u[1]
	movsd   %xmm2, -160(%rbp)

	# For v=2:
	movsd   -88(%rbp), %xmm2       # u0[2]
	movsd   -24(%rbp), %xmm3       # c1
	mulsd   %xmm3, %xmm2
	movsd   -128(%rbp), %xmm4      # us[2]
	movsd   -32(%rbp), %xmm5       # c2
	mulsd   %xmm5, %xmm4
	addsd   %xmm4, %xmm2
	movsd   16(%r11), %xmm6        # fr[2]
	movsd   16(%r10), %xmm7        # fl[2]
	subsd   %xmm7, %xmm6           # fr[2] - fl[2]
	movsd   -64(%rbp), %xmm7      # r
	mulsd   %xmm7, %xmm6           # r*(fr[2]-fl[2])
	movsd   -40(%rbp), %xmm7      # c3
	mulsd   %xmm7, %xmm6           # c3*r*(fr[2]-fl[2])
	subsd   %xmm6, %xmm2           # u[2]
	movsd   %xmm2, -168(%rbp)

	# For v=3:
	movsd   -96(%rbp), %xmm2       # u0[3]
	movsd   -24(%rbp), %xmm3       # c1
	mulsd   %xmm3, %xmm2
	movsd   -136(%rbp), %xmm4      # us[3]
	movsd   -32(%rbp), %xmm5       # c2
	mulsd   %xmm5, %xmm4
	addsd   %xmm4, %xmm2
	movsd   24(%r11), %xmm6        # fr[3]
	movsd   24(%r10), %xmm7        # fl[3]
	subsd   %xmm7, %xmm6           # fr[3] - fl[3]
	movsd   -64(%rbp), %xmm7      # r
	mulsd   %xmm7, %xmm6           # r*(fr[3]-fl[3])
	movsd   -40(%rbp), %xmm7      # c3
	mulsd   %xmm7, %xmm6           # c3*r*(fr[3]-fl[3])
	subsd   %xmm6, %xmm2           # u[3]
	movsd   %xmm2, -176(%rbp)

	# For v=4:
	movsd   -104(%rbp), %xmm2      # u0[4]
	movsd   -24(%rbp), %xmm3       # c1
	mulsd   %xmm3, %xmm2
	movsd   -144(%rbp), %xmm4      # us[4]
	movsd   -32(%rbp), %xmm5       # c2
	mulsd   %xmm5, %xmm4
	addsd   %xmm4, %xmm2
	movsd   32(%r11), %xmm6        # fr[4]
	movsd   32(%r10), %xmm7        # fl[4]
	subsd   %xmm7, %xmm6           # fr[4] - fl[4]
	movsd   -64(%rbp), %xmm7      # r
	mulsd   %xmm7, %xmm6           # r*(fr[4]-fl[4])
	movsd   -40(%rbp), %xmm7      # c3
	mulsd   %xmm7, %xmm6           # c3*r*(fr[4]-fl[4])
	subsd   %xmm6, %xmm2           # u[4]
	movsd   %xmm2, -184(%rbp)

	# rho = max(u[0], smalldens)
	movsd   -152(%rbp), %xmm0      # u[0]
	movsd   -48(%rbp), %xmm1       # smalldens
	comisd  %xmm1, %xmm0
	jae     .Lrho_ok
	movsd   %xmm1, %xmm0
.Lrho_ok:
	movsd   %xmm0, -192(%rbp)      # rho

	# vx = u[1]/rho
	movsd   -160(%rbp), %xmm0      # u[1]
	movsd   -192(%rbp), %xmm1      # rho
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -200(%rbp)      # vx

	# vy = u[2]/rho
	movsd   -168(%rbp), %xmm0      # u[2]
	movsd   -192(%rbp), %xmm1      # rho
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -208(%rbp)      # vy

	# vz = u[3]/rho
	movsd   -176(%rbp), %xmm0      # u[3]
	movsd   -192(%rbp), %xmm1      # rho
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -216(%rbp)      # vz

	# e = u[4]/rho
	movsd   -184(%rbp), %xmm0      # u[4]
	movsd   -192(%rbp), %xmm1      # rho
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -224(%rbp)      # e

	# e = max(smalle, e)
	movsd   -224(%rbp), %xmm0      # e
	movsd   -56(%rbp), %xmm1       # smalle
	comisd  %xmm1, %xmm0
	jge     .Le_ok
	movsd   %xmm1, %xmm0
.Le_ok:
	movsd   %xmm0, -224(%rbp)      # e (clamped)

	# ei = e - 0.5*(vx^2+vy^2+vz^2)
	movsd   -200(%rbp), %xmm0      # vx
	movsd   -208(%rbp), %xmm1      # vy
	movsd   -216(%rbp), %xmm2      # vz
	mulsd   %xmm0, %xmm0           # vx^2
	mulsd   %xmm1, %xmm1           # vy^2
	mulsd   %xmm2, %xmm2           # vz^2
	addsd   %xmm1, %xmm0           # vx^2 + vy^2
	addsd   %xmm2, %xmm0           # vx^2 + vy^2 + vz^2
	movsd   -320(%rbp), %xmm3      # 0.5
	mulsd   %xmm3, %xmm0           # 0.5*(vx^2+vy^2+vz^2)
	movsd   -224(%rbp), %xmm1      # e
	subsd   %xmm0, %xmm1           # e - 0.5*(...)
	movsd   %xmm1, -232(%rbp)      # ei

	# ei = max(smalle, ei)
	movsd   -232(%rbp), %xmm0      # ei
	movsd   -56(%rbp), %xmm1       # smalle
	comisd  %xmm1, %xmm0
	jge     .Lei_ok
	movsd   %xmm1, %xmm0
.Lei_ok:
	movsd   %xmm0, -232(%rbp)      # ei (clamped)

	# Store to b
	movsd   -192(%rbp), 0(%rbx)    # b[DENS] = rho
	movsd   -200(%rbp), 8(%rbx)    # b[VELX] = vx
	movsd   -208(%rbp), 16(%rbx)   # b[VELY] = vy
	movsd   -216(%rbp), 24(%rbx)   # b[VELZ] = vz
	movsd   -224(%rbp), 32(%rbx)   # b[ENER] = e
	movsd   -232(%rbp), 40(%rbx)   # b[EINT] = ei

	# Next iteration
	addq    $1, %r8
	jmp     .LLoop

.LDone:
	addq    $320, %rsp
	popq    %rbx
	popq    %r10
	popq    %r11
	popq    %r12
	popq    %r13
	popq    %r14
	popq    %r15
	leaveq
	ret
	.size spark_rkupdate, .-spark_rkupdate
