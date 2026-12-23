	.section .text
	.globl spark_rkupdate
	.type spark_rkupdate, @function

spark_rkupdate:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# s0
	movq	%rdx, %r14		# s
	movq	%rcx, %r15		# flux

	movsd	8(%rsp), %xmm0		# c1
	movsd	16(%rsp), %xmm1		# c2
	movsd	24(%rsp), %xmm2		# c3
	movsd	32(%rsp), %xmm3		# smalldens
	movsd	40(%rsp), %xmm4		# smalle
	movsd	(%r8), %xmm5		# dt
	movsd	(%r9), %xmm6		# dx
	mulsd	%xmm5, %xmm2		# theta = c3 * dt

	cmpq	$0, %r12
	je	.Ldone

	movq	$0, %r11

.Lloop:
	cmpq	%r12, %r11
	je	.Ldone

	movq	%r11, %rax
	imulq	$48, %rax		# state offset
	movq	%r11, %rbx
	imulq	$40, %rbx		# flux offset

	# Flux diff terms: (F+ - F-) / dx, then multiply by theta
	# For each component w (0..4): fd_w = (flux[5*(i+1)+w] - flux[5*i+w]) / dx * theta

	# fd_mass (w=0)
	movsd	0(%r15,%rbx), %xmm7
	movsd	40(%r15,%rbx), %xmm8
	subsd	%xmm8, %xmm7
	mulsd	%xmm2, %xmm7
	divsd	%xmm6, %xmm7		# fd_mass

	# fd_x (w=1)
	movsd	8(%r15,%rbx), %xmm8
	movsd	48(%r15,%rbx), %xmm9
	subsd	%xmm9, %xmm8
	mulsd	%xmm2, %xmm8
	divsd	%xmm6, %xmm8		# fd_x

	# fd_y (w=2)
	movsd	16(%r15,%rbx), %xmm9
	movsd	56(%r15,%rbx), %xmm10
	subsd	%xmm10, %xmm9
	mulsd	%xmm2, %xmm9
	divsd	%xmm6, %xmm9		# fd_y

	# fd_z (w=3)
	movsd	24(%r15,%rbx), %xmm10
	movsd	64(%r15,%rbx), %xmm11
	subsd	%xmm11, %xmm10
	mulsd	%xmm2, %xmm10
	divsd	%xmm6, %xmm10		# fd_z

	# fd_e (w=4)
	movsd	32(%r15,%rbx), %xmm11
	movsd	72(%r15,%rbx), %xmm12
	subsd	%xmm12, %xmm11
	mulsd	%xmm2, %xmm11
	divsd	%xmm6, %xmm11		# fd_e

	# Now compute the ~ values
	# We'll compute them in order and store in registers

	# rho~ = a*rho0 + b*rho_s - fd_mass
	movsd	0(%r13,%rax), %xmm13	# rho0
	movsd	0(%r14,%rax), %xmm14	# rho_s
	mulsd	%xmm0, %xmm13		# a*rho0
	mulsd	%xmm1, %xmm14		# b*rho_s
	addsd	%xmm14, %xmm13
	subsd	%xmm7, %xmm13		# rho~
	movsd	%xmm13, %xmm12		# xmm12 = rho~

	# m~_x = a*(rho0*vx0) + b*(rho_s*vxs) - fd_x
	movsd	0(%r13,%rax), %xmm13	# rho0
	movsd	8(%r13,%rax), %xmm14	# vx0
	mulsd	%xmm14, %xmm13		# rho0*vx0
	mulsd	%xmm0, %xmm13		# a*m0_x
	movsd	0(%r14,%rax), %xmm14	# rho_s
	movsd	8(%r14,%rax), %xmm15	# vxs
	mulsd	%xmm15, %xmm14		# rho_s*vxs
	mulsd	%xmm1, %xmm14		# b*ms_x
	addsd	%xmm14, %xmm13
	subsd	%xmm8, %xmm13		# m~_x

	# m~_y = a*(rho0*vy0) + b*(rho_s*vys) - fd_y
	movsd	0(%r13,%rax), %xmm14	# rho0
	movsd	16(%r13,%rax), %xmm15	# vy0
	mulsd	%xmm15, %xmm14		# rho0*vy0
	mulsd	%xmm0, %xmm14		# a*m0_y
	movsd	0(%r14,%rax), %xmm15	# rho_s
	movsd	16(%r14,%rax), %xmm13	# vys
	mulsd	%xmm13, %xmm15		# rho_s*vys
	mulsd	%xmm1, %xmm15		# b*ms_y
	addsd	%xmm15, %xmm14
	subsd	%xmm9, %xmm14		# m~_y

	# m~_z = a*(rho0*vz0) + b*(rho_s*vzs) - fd_z
	movsd	0(%r13,%rax), %xmm15	# rho0
	movsd	24(%r13,%rax), %xmm13	# vz0
	mulsd	%xmm13, %xmm15		# rho0*vz0
	mulsd	%xmm0, %xmm15		# a*m0_z
	movsd	0(%r14,%rax), %xmm13	# rho_s
	movsd	24(%r14,%rax), %xmm14	# vzs
	mulsd	%xmm14, %xmm13		# rho_s*vzs
	mulsd	%xmm1, %xmm13		# b*ms_z
	addsd	%xmm13, %xmm15
	subsd	%xmm10, %xmm15		# m~_z

	# E~ = a*(rho0*q0) + b*(rho_s*qs) - fd_e
	movsd	0(%r13,%rax), %xmm13	# rho0
	movsd	32(%r13,%rax), %xmm14	# q0
	mulsd	%xmm14, %xmm13		# rho0*q0
	mulsd	%xmm0, %xmm13		# a*(rho0*q0)
	movsd	0(%r14,%rax), %xmm14	# rho_s
	movsd	32(%r14,%rax), %xmm15	# qs
	mulsd	%xmm15, %xmm14		# rho_s*qs
	mulsd	%xmm1, %xmm14		# b*(rho_s*qs)
	addsd	%xmm14, %xmm13
	subsd	%xmm11, %xmm13		# E~

	# Now we have:
	# xmm12 = rho~
	# xmm13 = m~_x
	# xmm14 = m~_y
	# xmm15 = m~_z
	# Need to save E~ somewhere. Let me use xmm7 since flux diffs are done.
	movsd	%xmm13, %xmm7		# xmm7 = E~

	# rho+ = max(rho~, smalldens)
	maxsd	%xmm3, %xmm12		# xmm12 = rho+

	# u+_x = m~_x / rho+
	divsd	%xmm12, %xmm13		# xmm13 = u+_x
	# u+_y = m~_y / rho+
	divsd	%xmm12, %xmm14		# xmm14 = u+_y
	# u+_z = m~_z / rho+
	divsd	%xmm12, %xmm15		# xmm15 = u+_z

	# q+ = max(smalle, E~ / rho+)
	divsd	%xmm12, %xmm7		# xmm7 = E~/rho+
	maxsd	%xmm4, %xmm7		# xmm7 = q+

	# Store rho+, u+_x, u+_y, u+_z, q+
	movsd	%xmm12, 0(%r14,%rax)		# rho+
	movsd	%xmm13, 8(%r14,%rax)		# u+_x
	movsd	%xmm14, 16(%r14,%rax)		# u+_y
	movsd	%xmm15, 24(%r14,%rax)		# u+_z
	movsd	%xmm7, 32(%r14,%rax)		# q+

	# k+ = 0.5 * (u+_x^2 + u+_y^2 + u+_z^2)
	mulsd	%xmm13, %xmm13		# u+_x^2
	mulsd	%xmm14, %xmm14		# u+_y^2
	addsd	%xmm14, %xmm13
	mulsd	%xmm15, %xmm15		# u+_z^2
	addsd	%xmm15, %xmm13
	# k+ = xmm13 * 0.5
	# Use a hardcoded 0.5
	movsd	.Lhalf, %xmm11
	mulsd	%xmm11, %xmm13		# k+

	# e+ = max(smalle, q+ - k+)
	subsd	%xmm13, %xmm7		# q+ - k+
	maxsd	%xmm4, %xmm7		# e+

	movsd	%xmm7, 40(%r14,%rax)		# e+

	addq	$1, %r11
	jmp	.Lloop

.Ldone:
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size spark_rkupdate, .-spark_rkupdate

	.section .rodata
.Lhalf:
	.long 0
	.long 0x3FE0000000000000
