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
	subq    $48, %rsp

	# Arguments:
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

	leaq    5(%r10), %r11          # fr = flux + 5*(i+1)

	# Load a[0..4]
	movsd   0(%rax), %xmm0         # a[DENS]
	movsd   8(%rax), %xmm1         # a[VELX]
	movsd   16(%rax), %xmm2        # a[VELY]
	movsd   24(%rax), %xmm3        # a[VELZ]
	movsd   32(%rax), %xmm4        # a[ENER]

	# u0[0] = a[DENS]
	movsd   %xmm0, %xmm7           # u0[0]

	# u0[1] = a[DENS] * a[VELX]
	movsd   %xmm0, %xmm6
	mulsd   %xmm1, %xmm6           # u0[1]

	# u0[2] = a[DENS] * a[VELY]
	movsd   %xmm0, %xmm5
	mulsd   %xmm2, %xmm5           # u0[2]

	# u0[3] = a[DENS] * a[VELZ]
	movsd   %xmm0, %xmm8
	mulsd   %xmm3, %xmm8           # u0[3]

	# u0[4] = a[DENS] * a[ENER]
	movsd   %xmm0, %xmm9
	mulsd   %xmm4, %xmm9           # u0[4]

	# Load b[0..4]
	movsd   0(%rbx), %xmm0         # b[DENS]
	movsd   8(%rbx), %xmm1         # b[VELX]
	movsd   16(%rbx), %xmm2        # b[VELY]
	movsd   24(%rbx), %xmm3        # b[VELZ]
	movsd   32(%rbx), %xmm4        # b[ENER]

	# us[0] = b[DENS]
	movsd   %xmm0, %xmm10          # us[0]

	# us[1] = b[DENS] * b[VELX]
	movsd   %xmm0, %xmm11
	mulsd   %xmm1, %xmm11          # us[1]

	# us[2] = b[DENS] * b[VELY]
	movsd   %xmm0, %xmm12
	mulsd   %xmm2, %xmm12          # us[2]

	# us[3] = b[DENS] * b[VELZ]
	movsd   %xmm0, %xmm13
	mulsd   %xmm3, %xmm13          # us[3]

	# us[4] = b[DENS] * b[ENER]
	movsd   %xmm0, %xmm14
	mulsd   %xmm4, %xmm14          # us[4]

	# Load constants
	movsd   -24(%rbp), %xmm15      # c1
	movsd   -32(%rbp), %xmm0       # c2
	movsd   -40(%rbp), %xmm1       # c3
	movsd   -64(%rbp), %xmm2       # r

	# For v=0: u[0] = c1*u0[0] + c2*us[0] - c3*r*(fr[0]-fl[0])
	movsd   %xmm7, %xmm3
	mulsd   %xmm15, %xmm3          # c1*u0[0]
	movsd   %xmm10, %xmm4
	mulsd   %xmm0, %xmm4           # c2*us[0]
	addsd   %xmm4, %xmm3
	movsd   0(%r11), %xmm5
	movsd   0(%r10), %xmm6
	subsd   %xmm6, %xmm5           # fr[0]-fl[0]
	mulsd   %xmm2, %xmm5           # r*(fr[0]-fl[0])
	mulsd   %xmm1, %xmm5           # c3*r*(fr[0]-fl[0])
	subsd   %xmm5, %xmm3           # u[0]
	movsd   %xmm3, %xmm7           # u[0]

	# For v=1: u[1] = c1*u0[1] + c2*us[1] - c3*r*(fr[1]-fl[1])
	movsd   %xmm6, %xmm8
	mulsd   %xmm15, %xmm8          # c1*u0[1]
	movsd   %xmm11, %xmm9
	mulsd   %xmm0, %xmm9           # c2*us[1]
	addsd   %xmm9, %xmm8
	movsd   8(%r11), %xmm10
	movsd   8(%r10), %xmm12
	subsd   %xmm12, %xmm10         # fr[1]-fl[1]
	mulsd   %xmm2, %xmm10          # r*(fr[1]-fl[1])
	mulsd   %xmm1, %xmm10          # c3*r*(fr[1]-fl[1])
	subsd   %xmm10, %xmm8          # u[1]
	movsd   %xmm8, %xmm6           # u[1]

	# For v=2: u[2] = c1*u0[2] + c2*us[2] - c3*r*(fr[2]-fl[2])
	movsd   %xmm5, %xmm3
	mulsd   %xmm15, %xmm3          # c1*u0[2]
	movsd   %xmm12, %xmm4
	mulsd   %xmm0, %xmm4           # c2*us[2]
	addsd   %xmm4, %xmm3
	movsd   16(%r11), %xmm5
	movsd   16(%r10), %xmm10
	subsd   %xmm10, %xmm5          # fr[2]-fl[2]
	mulsd   %xmm2, %xmm5           # r*(fr[2]-fl[2])
	mulsd   %xmm1, %xmm5           # c3*r*(fr[2]-fl[2])
	subsd   %xmm5, %xmm3           # u[2]
	movsd   %xmm3, %xmm5           # u[2]

	# For v=3: u[3] = c1*u0[3] + c2*us[3] - c3*r*(fr[3]-fl[3])
	movsd   %xmm8, %xmm11
	mulsd   %xmm15, %xmm11         # c1*u0[3]
	movsd   %xmm13, %xmm12
	mulsd   %xmm0, %xmm12          # c2*us[3]
	addsd   %xmm12, %xmm11
	movsd   24(%r11), %xmm13
	movsd   24(%r10), %xmm14
	subsd   %xmm14, %xmm13         # fr[3]-fl[3]
	mulsd   %xmm2, %xmm13          # r*(fr[3]-fl[3])
	mulsd   %xmm1, %xmm13          # c3*r*(fr[3]-fl[3])
	subsd   %xmm13, %xmm11         # u[3]
	movsd   %xmm11, %xmm10         # u[3]

	# For v=4: u[4] = c1*u0[4] + c2*us[4] - c3*r*(fr[4]-fl[4])
	movsd   %xmm9, %xmm4
	mulsd   %xmm15, %xmm4          # c1*u0[4]
	movsd   %xmm14, %xmm5
	mulsd   %xmm0, %xmm5           # c2*us[4]
	addsd   %xmm5, %xmm4
	movsd   32(%r11), %xmm6
	movsd   32(%r10), %xmm7
	subsd   %xmm7, %xmm6           # fr[4]-fl[4]
	mulsd   %xmm2, %xmm6           # r*(fr[4]-fl[4])
	mulsd   %xmm1, %xmm6           # c3*r*(fr[4]-fl[4])
	subsd   %xmm6, %xmm4           # u[4]
	movsd   %xmm4, %xmm9           # u[4]

	# Now: u[0] in xmm7, u[1] in xmm6, u[2] in xmm5, u[3] in xmm10, u[4] in xmm9
	# rho = max(u[0], smalldens)
	movsd   -48(%rbp), %xmm0       # smalldens
	movsd   %xmm7, %xmm1
	comisd  %xmm0, %xmm1
	jae     .Lrho_ok
	movsd   %xmm0, %xmm1
.Lrho_ok:
	movsd   %xmm1, %xmm7           # rho in xmm7

	# vx = u[1]/rho
	movsd   %xmm6, %xmm0
	divsd   %xmm7, %xmm0           # vx
	movsd   %xmm0, %xmm6           # vx

	# vy = u[2]/rho
	movsd   %xmm5, %xmm0
	divsd   %xmm7, %xmm0           # vy
	movsd   %xmm0, %xmm5           # vy

	# vz = u[3]/rho
	movsd   %xmm10, %xmm0
	divsd   %xmm7, %xmm0           # vz
	movsd   %xmm0, %xmm10          # vz

	# e = u[4]/rho
	movsd   %xmm9, %xmm0
	divsd   %xmm7, %xmm0           # e
	movsd   %xmm0, %xmm9           # e

	# e = max(smalle, e)
	movsd   -56(%rbp), %xmm1
	movsd   %xmm9, %xmm0
	comisd  %xmm1, %xmm0
	jge     .Le_ok
	movsd   %xmm1, %xmm0
.Le_ok:
	movsd   %xmm0, %xmm9           # clamped e

	# ei = e - 0.5*(vx^2+vy^2+vz^2)
	movsd   %xmm6, %xmm0           # vx
	mulsd   %xmm0, %xmm0           # vx^2
	movsd   %xmm5, %xmm1           # vy
	mulsd   %xmm1, %xmm1           # vy^2
	movsd   %xmm10, %xmm2          # vz
	mulsd   %xmm2, %xmm2           # vz^2
	addsd   %xmm1, %xmm0           # vx^2+vy^2
	addsd   %xmm2, %xmm0           # vx^2+vy^2+vz^2

	movabsq $0x3FE0000000000000, %rax
	mulsd   %xmm0, %xmm0           # This is wrong, let me fix

	# Let me redo this part more carefully
	# We need 0.5 * (vx^2 + vy^2 + vz^2)
	# xmm0 currently holds vx^2+vy^2+vz^2 from above computation
	# Actually let me recompute cleanly

	# Recompute kinetic energy part
	movsd   %xmm6, %xmm0           # vx
	mulsd   %xmm0, %xmm0           # vx^2
	movsd   %xmm5, %xmm1           # vy
	mulsd   %xmm1, %xmm1           # vy^2
	movsd   %xmm10, %xmm2          # vz
	mulsd   %xmm2, %xmm2           # vz^2
	addsd   %xmm1, %xmm0           # vx^2+vy^2
	addsd   %xmm2, %xmm0           # total

	# Multiply by 0.5
	movabsq $0x3FE0000000000000, %rax
	movq    %rax, %xmm3
	mulsd   %xmm3, %xmm0           # 0.5*(vx^2+vy^2+vz^2)

	# ei = e - 0.5*(...)
	movsd   %xmm9, %xmm1
	subsd   %xmm0, %xmm1           # ei

	# ei = max(smalle, ei)
	movsd   -56(%rbp), %xmm2
	movsd   %xmm1, %xmm0
	comisd  %xmm2, %xmm0
	jge     .Lei_ok
	movsd   %xmm2, %xmm0
.Lei_ok:

	# Store results to b
	movsd   %xmm7, 0(%rbx)         # b[DENS] = rho
	movsd   %xmm6, 8(%rbx)         # b[VELX] = vx
	movsd   %xmm5, 16(%rbx)        # b[VELY] = vy
	movsd   %xmm10, 24(%rbx)       # b[VELZ] = vz
	movsd   %xmm9, 32(%rbx)        # b[ENER] = e
	movsd   %xmm0, 40(%rbx)        # b[EINT] = ei

	# Next iteration
	addq    $1, %r8
	jmp     .LLoop

.LDone:
	addq    $48, %rsp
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
