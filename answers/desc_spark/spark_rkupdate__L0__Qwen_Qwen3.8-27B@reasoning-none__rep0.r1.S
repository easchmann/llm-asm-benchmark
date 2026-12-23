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
	pushq   %r9
	pushq   %r8
	pushq   %rbx
	subq    $320, %rsp

	# Constants: r = dt/dx, c1, c2, c3, smalldens, smalle
	# dt is in xmm1, dx in xmm2
	movsd   %xmm0, -8(%rbp)    # n (actually n is in rdi, but let's store what we need)
	# Actually, let me re-read the calling convention
	# rdi: n
	# rsi: s0
	# rdx: s
	# rcx: flux
	# r8: dt
	# r9: dx
	# xmm0: c1
	# xmm1: c2
	# xmm2: c3
	# xmm3: smalldens
	# xmm4: smalle

	# Store scalar arguments in xmm registers for reuse
	movsd   %xmm0, -8(%rbp)    # c1
	movsd   %xmm1, -16(%rbp)   # c2
	movsd   %xmm2, -24(%rbp)   # c3
	movsd   %xmm3, -32(%rbp)   # smalldens
	movsd   %xmm4, -40(%rbp)   # smalle

	# Compute r = dt/dx
	# dt and dx are passed as integers in r8 and r9? No, they're doubles.
	# Wait, looking at the function signature: double dt, double dx
	# In System V AMD64 ABI, the first 6 integer args go in rdi, rsi, rdx, rcx, r8, r9
	# The next integer arg goes in the 7th stack slot
	# But dt, dx are doubles (floating point), so they go in xmm registers
	# Let me recount:
	# void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1, double c2, double c3, double smalldens, double smalle)
	# 
	# Integer args: n (rdi), s0 (rsi), s (rdx), flux (rcx)
	# Floating point args: dt (xmm0), dx (xmm1), c1 (xmm2), c2 (xmm3), c3 (xmm4), smalldens (xmm5), smalle (xmm6)
	#
	# So:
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

	# Store them properly
	movsd   %xmm0, -8(%rbp)    # dt
	movsd   %xmm1, -16(%rbp)   # dx
	movsd   %xmm2, -24(%rbp)   # c1
	movsd   %xmm3, -32(%rbp)   # c2
	movsd   %xmm4, -40(%rbp)   # c3
	movsd   %xmm5, -48(%rbp)   # smalldens
	movsd   %xmm6, -56(%rbp)   # smalle

	# Compute r = dt/dx
	movsd   -8(%rbp), %xmm0
	movsd   -16(%rbp), %xmm1
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -64(%rbp)   # r

	movq    %rdi, %r12
	movq    %rsi, %r13
	movq    %rdx, %r14
	movq    %rcx, %r15
	movq    $0, %r8

	# 0.5 constant
	movq    $0x3FE0000000000000, -320(%rbp)

.Loop:
	cmpq    %r8, %r12
	jge     .LDone

	# Compute pointers
	movq    %r8, %rax
	imulq   $6, %rax
	addq    %r13, %rax       # a = s0 + 6*i
	movq    %r8, %rbx
	imulq   $6, %rbx
	addq    %r14, %rbx       # b = s + 6*i
	movq    %r8, %rcx
	imulq   $5, %rcx
	addq    %r15, %rcx       # fl = flux + 5*i
	movq    %r8, %r9
	leaq    1(%r9), %r9
	imulq   $5, %r9
	addq    %r15, %r9        # fr = flux + 5*(i+1)

	# Load a[0..5]
	movsd   0(%rax), -72(%rbp)   # a[DENS]
	movsd   8(%rax), -80(%rbp)   # a[VELX]
	movsd   16(%rax), -88(%rbp)  # a[VELY]
	movsd   24(%rax), -96(%rbp)  # a[VELZ]
	movsd   32(%rax), -104(%rbp) # a[ENER]

	# Load b[0..5]
	movsd   0(%rbx), -112(%rbp)  # b[DENS]
	movsd   8(%rbx), -120(%rbp)  # b[VELX]
	movsd   16(%rbx), -128(%rbp) # b[VELY]
	movsd   24(%rbx), -136(%rbp) # b[VELZ]
	movsd   32(%rbx), -144(%rbp) # b[ENER]

	# Load fl[0..4]
	movsd   0(%rcx), -152(%rbp)  # fl[0]
	movsd   8(%rcx), -160(%rbp)  # fl[1]
	movsd   16(%rcx), -168(%rbp) # fl[2]
	movsd   24(%rcx), -176(%rbp) # fl[3]
	movsd   32(%rcx), -184(%rbp) # fl[4]

	# Load fr[0..4]
	movsd   0(%r9), -192(%rbp)   # fr[0]
	movsd   8(%r9), -200(%rbp)   # fr[1]
	movsd   16(%r9), -208(%rbp)  # fr[2]
	movsd   24(%r9), -216(%rbp)  # fr[3]
	movsd   32(%r9), -224(%rbp)  # fr[4]

	# Compute u[0] = c1*u0[0] + c2*us[0] + c3*(-r*(fr[0]-fl[0]))
	# u0[0] = a[DENS]
	# us[0] = b[DENS]
	# u0[0] = a[DENS]
	# u0[0..4] = { a[DENS], a[DENS]*a[VELX], a[DENS]*a[VELY], a[DENS]*a[VELZ], a[DENS]*a[ENER] }
	# us[0..4] = { b[DENS], b[DENS]*b[VELX], b[DENS]*b[VELY], b[DENS]*b[VELZ], b[DENS]*b[ENER] }

	# u[0]: c1*a[DENS] + c2*b[DENS] + c3*(-r*(fr[0]-fl[0]))
	movsd   -72(%rbp), %xmm0     # a[DENS]
	movsd   -24(%rbp), %xmm1     # c1
	mulsd   %xmm1, %xmm0
	movsd   -112(%rbp), %xmm2    # b[DENS]
	movsd   -32(%rbp), %xmm3     # c2
	mulsd   %xmm3, %xmm2
	addsd   %xmm2, %xmm0
	movsd   -192(%rbp), %xmm4    # fr[0]
	movsd   -152(%rbp), %xmm5    # fl[0]
	subsd   %xmm5, %xmm4
	movsd   -64(%rbp), %xmm6     # r
	mulsd   %xmm6, %xmm4
	movsd   -40(%rbp), %xmm7     # c3
	mulsd   %xmm7, %xmm4
	subsd   %xmm4, %xmm0
	movsd   %xmm0, -232(%rbp)    # u[0]

	# u[1]: c1*(a[DENS]*a[VELX]) + c2*(b[DENS]*b[VELX]) + c3*(-r*(fr[1]-fl[1]))
	movsd   -72(%rbp), %xmm0     # a[DENS]
	movsd   -80(%rbp), %xmm1     # a[VELX]
	mulsd   %xmm1, %xmm0
	movsd   -24(%rbp), %xmm2     # c1
	mulsd   %xmm2, %xmm0
	movsd   -112(%rbp), %xmm3    # b[DENS]
	movsd   -120(%rbp), %xmm4    # b[VELX]
	mulsd   %xmm4, %xmm3
	movsd   -32(%rbp), %xmm5     # c2
	mulsd   %xmm5, %xmm3
	addsd   %xmm3, %xmm0
	movsd   -200(%rbp), %xmm6    # fr[1]
	movsd   -160(%rbp), %xmm7    # fl[1]
	subsd   %xmm7, %xmm6
	movsd   -64(%rbp), %xmm1     # r
	mulsd   %xmm1, %xmm6
	movsd   -40(%rbp), %xmm2     # c3
	mulsd   %xmm2, %xmm6
	subsd   %xmm6, %xmm0
	movsd   %xmm0, -240(%rbp)    # u[1]

	# u[2]: c1*(a[DENS]*a[VELY]) + c2*(b[DENS]*b[VELY]) + c3*(-r*(fr[2]-fl[2]))
	movsd   -72(%rbp), %xmm0     # a[DENS]
	movsd   -88(%rbp), %xmm1     # a[VELY]
	mulsd   %xmm1, %xmm0
	movsd   -24(%rbp), %xmm2     # c1
	mulsd   %xmm2, %xmm0
	movsd   -112(%rbp), %xmm3    # b[DENS]
	movsd   -128(%rbp), %xmm4    # b[VELY]
	mulsd   %xmm4, %xmm3
	movsd   -32(%rbp), %xmm5     # c2
	mulsd   %xmm5, %xmm3
	addsd   %xmm3, %xmm0
	movsd   -208(%rbp), %xmm6    # fr[2]
	movsd   -168(%rbp), %xmm7    # fl[2]
	subsd   %xmm7, %xmm6
	movsd   -64(%rbp), %xmm1     # r
	mulsd   %xmm1, %xmm6
	movsd   -40(%rbp), %xmm2     # c3
	mulsd   %xmm2, %xmm6
	subsd   %xmm6, %xmm0
	movsd   %xmm0, -248(%rbp)    # u[2]

	# u[3]: c1*(a[DENS]*a[VELZ]) + c2*(b[DENS]*b[VELZ]) + c3*(-r*(fr[3]-fl[3]))
	movsd   -72(%rbp), %xmm0     # a[DENS]
	movsd   -96(%rbp), %xmm1     # a[VELZ]
	mulsd   %xmm1, %xmm0
	movsd   -24(%rbp), %xmm2     # c1
	mulsd   %xmm2, %xmm0
	movsd   -112(%rbp), %xmm3    # b[DENS]
	movsd   -136(%rbp), %xmm4    # b[VELZ]
	mulsd   %xmm4, %xmm3
	movsd   -32(%rbp), %xmm5     # c2
	mulsd   %xmm5, %xmm3
	addsd   %xmm3, %xmm0
	movsd   -216(%rbp), %xmm6    # fr[3]
	movsd   -176(%rbp), %xmm7    # fl[3]
	subsd   %xmm7, %xmm6
	movsd   -64(%rbp), %xmm1     # r
	mulsd   %xmm1, %xmm6
	movsd   -40(%rbp), %xmm2     # c3
	mulsd   %xmm2, %xmm6
	subsd   %xmm6, %xmm0
	movsd   %xmm0, -256(%rbp)    # u[3]

	# u[4]: c1*(a[DENS]*a[ENER]) + c2*(b[DENS]*b[ENER]) + c3*(-r*(fr[4]-fl[4]))
	movsd   -72(%rbp), %xmm0     # a[DENS]
	movsd   -104(%rbp), %xmm1    # a[ENER]
	mulsd   %xmm1, %xmm0
	movsd   -24(%rbp), %xmm2     # c1
	mulsd   %xmm2, %xmm0
	movsd   -112(%rbp), %xmm3    # b[DENS]
	movsd   -144(%rbp), %xmm4    # b[ENER]
	mulsd   %xmm4, %xmm3
	movsd   -32(%rbp), %xmm5     # c2
	mulsd   %xmm5, %xmm3
	addsd   %xmm3, %xmm0
	movsd   -224(%rbp), %xmm6    # fr[4]
	movsd   -184(%rbp), %xmm7    # fl[4]
	subsd   %xmm7, %xmm6
	movsd   -64(%rbp), %xmm1     # r
	mulsd   %xmm1, %xmm6
	movsd   -40(%rbp), %xmm2     # c3
	mulsd   %xmm2, %xmm6
	subsd   %xmm6, %xmm0
	movsd   %xmm0, -264(%rbp)    # u[4]

	# rho = max(u[0], smalldens)
	movsd   -232(%rbp), %xmm0    # u[0]
	movsd   -48(%rbp), %xmm1     # smalldens
	comisd  %xmm1, %xmm0
	jae     .Lrho_ok
	movsd   %xmm1, %xmm0
.Lrho_ok:
	movsd   %xmm0, -272(%rbp)    # rho

	# vx = u[1]/rho
	movsd   -240(%rbp), %xmm0    # u[1]
	movsd   -272(%rbp), %xmm1    # rho
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -280(%rbp)    # vx

	# vy = u[2]/rho
	movsd   -248(%rbp), %xmm0    # u[2]
	movsd   -272(%rbp), %xmm1    # rho
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -288(%rbp)    # vy

	# vz = u[3]/rho
	movsd   -256(%rbp), %xmm0    # u[3]
	movsd   -272(%rbp), %xmm1    # rho
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -296(%rbp)    # vz

	# e = u[4]/rho
	movsd   -264(%rbp), %xmm0    # u[4]
	movsd   -272(%rbp), %xmm1    # rho
	divsd   %xmm1, %xmm0
	movsd   %xmm0, -304(%rbp)    # e

	# e = max(smalle, e)
	movsd   -304(%rbp), %xmm0    # e
	movsd   -56(%rbp), %xmm1     # smalle
	comisd  %xmm1, %xmm0
	jge     .Le_ok
	movsd   %xmm1, %xmm0
.Le_ok:
	movsd   %xmm0, -304(%rbp)    # e (clamped)

	# ei = e - 0.5*(vx^2+vy^2+vz^2)
	movsd   -280(%rbp), %xmm0    # vx
	movsd   -288(%rbp), %xmm1    # vy
	movsd   -296(%rbp), %xmm2    # vz
	mulsd   %xmm0, %xmm0         # vx^2
	mulsd   %xmm1, %xmm1         # vy^2
	mulsd   %xmm2, %xmm2         # vz^2
	addsd   %xmm1, %xmm0         # vx^2 + vy^2
	addsd   %xmm2, %xmm0         # vx^2 + vy^2 + vz^2
	movsd   -320(%rbp), %xmm3    # 0.5
	mulsd   %xmm3, %xmm0         # 0.5*(vx^2+vy^2+vz^2)
	movsd   -304(%rbp), %xmm1    # e
	subsd   %xmm0, %xmm1         # e - 0.5*(...)
	movsd   %xmm1, -312(%rbp)    # ei

	# ei = max(smalle, ei)
	movsd   -312(%rbp), %xmm0    # ei
	movsd   -56(%rbp), %xmm1     # smalle
	comisd  %xmm1, %xmm0
	jge     .Lei_ok
	movsd   %xmm1, %xmm0
.Lei_ok:
	movsd   %xmm0, -312(%rbp)    # ei (clamped)

	# Store to b
	movsd   -272(%rbp), 0(%rbx)   # b[DENS] = rho
	movsd   -280(%rbp), 8(%rbx)   # b[VELX] = vx
	movsd   -288(%rbp), 16(%rbx)  # b[VELY] = vy
	movsd   -296(%rbp), 24(%rbx)  # b[VELZ] = vz
	movsd   -304(%rbp), 32(%rbx)  # b[ENER] = e
	movsd   -312(%rbp), 40(%rbx)  # b[EINT] = ei

	# Next iteration
	addq    $1, %r8
	jmp     .Loop

.LDone:
	addq    $320, %rsp
	popq    %rbx
	popq    %r8
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r12
	popq    %r13
	popq    %r14
	popq    %r15
	leaveq
	ret
	.size spark_rkupdate, .-spark_rkupdate
