	.section .data
.align 8
.Lhalf:
	.quad	0x3FE0000000000000
	.size .Lhalf, 8

	.section .text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
spark_rkupdate:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# s0
	movq	%rdx, %r14		# s
	movq	%rcx, %r15		# flux

	movsd	8(%rsp), %xmm0		# c1
	movsd	16(%rsp), %xmm1		# c2
	movsd	24(%rsp), %xmm2		# c3
	movsd	32(%rsp), %xmm3		# smalldens
	movsd	40(%rsp), %xmm4		# smalle
	movsd	%r8, %xmm5		# dt
	movsd	%r9, %xmm6		# dx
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

	# Flux diff terms
	movsd	0(%r15,%rbx), %xmm7
	movsd	40(%r15,%rbx), %xmm8
	subsd	%xmm8, %xmm7
	mulsd	%xmm2, %xmm7
	divsd	%xmm6, %xmm7		# fd_mass

	movsd	8(%r15,%rbx), %xmm8
	movsd	48(%r15,%rbx), %xmm9
	subsd	%xmm9, %xmm8
	mulsd	%xmm2, %xmm8
	divsd	%xmm6, %xmm8		# fd_x

	movsd	16(%r15,%rbx), %xmm9
	movsd	56(%r15,%rbx), %xmm10
	subsd	%xmm10, %xmm9
	mulsd	%xmm2, %xmm9
	divsd	%xmm6, %xmm9		# fd_y

	movsd	24(%r15,%rbx), %xmm10
	movsd	64(%r15,%rbx), %xmm11
	subsd	%xmm11, %xmm10
	mulsd	%xmm2, %xmm10
	divsd	%xmm6, %xmm10		# fd_z

	movsd	32(%r15,%rbx), %xmm11
	movsd	72(%r15,%rbx), %xmm12
	subsd	%xmm12, %xmm11
	mulsd	%xmm2, %xmm11
	divsd	%xmm6, %xmm11		# fd_e

	# rho~
	movsd	0(%r13,%rax), %xmm12
	mulsd	%xmm0, %xmm12
	movsd	0(%r14,%rax), %xmm13
	mulsd	%xmm1, %xmm13
	addsd	%xmm13, %xmm12
	addsd	%xmm7, %xmm12		# rho~

	# m~_x
	movsd	0(%r13,%rax), %xmm13
	mulsd	8(%r13,%rax), %xmm13
	mulsd	%xmm0, %xmm13
	movsd	0(%r14,%rax), %xmm14
	mulsd	8(%r14,%rax), %xmm14
	mulsd	%xmm1, %xmm14
	addsd	%xmm14, %xmm13
	addsd	%xmm8, %xmm13		# m~_x

	# m~_y
	movsd	0(%r13,%rax), %xmm14
	mulsd	16(%r13,%rax), %xmm14
	mulsd	%xmm0, %xmm14
	movsd	0(%r14,%rax), %xmm15
	mulsd	16(%r14,%rax), %xmm15
	mulsd	%xmm1, %xmm15
	addsd	%xmm15, %xmm14
	addsd	%xmm9, %xmm14		# m~_y

	# m~_z
	movsd	0(%r13,%rax), %xmm15
	mulsd	24(%r13,%rax), %xmm15
	mulsd	%xmm0, %xmm15
	movsd	0(%r14,%rax), %xmm7
	mulsd	24(%r14,%rax), %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm7, %xmm15
	addsd	%xmm10, %xmm15		# m~_z

	# E~
	movsd	0(%r13,%rax), %xmm7
	mulsd	32(%r13,%rax), %xmm7
	mulsd	%xmm0, %xmm7
	movsd	0(%r14,%rax), %xmm8
	mulsd	32(%r14,%rax), %xmm8
	mulsd	%xmm1, %xmm8
	addsd	%xmm8, %xmm7
	addsd	%xmm11, %xmm7		# E~

	# rho+ = max(rho~, smalldens)
	maxsd	%xmm3, %xmm12

	# u+ = m~ / rho+
	divsd	%xmm12, %xmm13		# u+_x
	divsd	%xmm12, %xmm14		# u+_y
	divsd	%xmm12, %xmm15		# u+_z

	# q+ = max(smalle, E~/rho+)
	divsd	%xmm12, %xmm7		# E~/rho+
	maxsd	%xmm4, %xmm7		# q+

	# Store rho+, u+_x, u+_y, u+_z, q+
	movsd	%xmm12, 0(%r14,%rax)
	movsd	%xmm13, 8(%r14,%rax)
	movsd	%xmm14, 16(%r14,%rax)
	movsd	%xmm15, 24(%r14,%rax)
	movsd	%xmm7, 32(%r14,%rax)

	# k+ = 0.5 * (u+_x^2 + u+_y^2 + u+_z^2)
	# Recompute squares from stored values or keep in regs? 
	# u+_x is no longer in a register. Let me reload or compute before storing.
	# Actually, I can compute k+ before storing q+, but I need u+ components.
	# Let me compute k+ using the values before I overwrite.
	# u+_x was in xmm13, u+_y in xmm14, u+_z in xmm15.
	# I just stored them. Let me compute k+ using those values, but they're still in the registers!
	# Yes, movsd to memory doesn't clobber the source register.
	
	mulsd	%xmm13, %xmm13		# u+_x^2 (overwrites u+_x, but already stored)
	mulsd	%xmm14, %xmm14		# u+_y^2
	addsd	%xmm14, %xmm13
	mulsd	%xmm15, %xmm15		# u+_z^2
	addsd	%xmm15, %xmm13
	mulsd	.Lhalf, %xmm13		# k+

	# e+ = max(smalle, q+ - k+)
	# q+ was in xmm7, already stored. Reload from memory or keep?
	# xmm7 still has q+! movsd to memory doesn't clobber source.
	subsd	%xmm13, %xmm7		# q+ - k+
	maxsd	%xmm4, %xmm7		# e+

	movsd	%xmm7, 40(%r14,%rax)		# e+

	addq	$1, %r11
	jmp	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size spark_rkupdate, .-spark_rkupdate
