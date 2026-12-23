	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function

spark_rkupdate:
	# rdi=n, rsi=s0, rdx=s, rcx=flux, xmm0=dt, xmm1=dx
	# [rsp+8]=c1, [rsp+16]=c2, [rsp+24]=c3, [rsp+32]=smalldens, [rsp+40]=smalle
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	subq	$16, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	# c1 at rsp+72, c2 at rsp+80, c3 at rsp+88, smalldens at rsp+96, smalle at rsp+104
	movsd	72(%rsp), %xmm2
	movsd	80(%rsp), %xmm3
	movsd	88(%rsp), %xmm4

	# factor = c3 * dt / dx
	divsd	%xmm1, %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, -8(%rbp)    # save factor to stack (rbp not set yet, but rsp is)
	# Actually let me just use a stack slot
	# I'll save at [rsp+16] which is free
	movsd	%xmm0, 16(%rsp)

	movsd	96(%rsp), %xmm5    # smalldens
	movsd	104(%rsp), %xmm6   # smalle

	movq	$0, %r8

.Lloop:
	cmpq	%r12, %r8
	jge	.Ldone

	movq	%r8, %rax
	imulq	$6, %rax
	leaq	(%r13, %rax), %rbx
	leaq	(%r14, %rax), %rcx

	movq	%r8, %rax
	imulq	$5, %rax
	leaq	(%r15, %rax), %r11
	leaq	5(%r11), %r9

	# s0 conserved
	movsd	0(%rbx), %xmm7
	movsd	8(%rbx), %xmm8
	mulsd	%xmm7, %xmm8
	movsd	16(%rbx), %xmm9
	mulsd	%xmm7, %xmm9
	movsd	24(%rbx), %xmm10
	mulsd	%xmm7, %xmm10
	movsd	32(%rbx), %xmm11
	mulsd	%xmm7, %xmm11

	# s conserved
	movsd	0(%rcx), %xmm12
	movsd	8(%rcx), %xmm13
	mulsd	%xmm12, %xmm13
	movsd	16(%rcx), %xmm14
	mulsd	%xmm12, %xmm14
	movsd	24(%rcx), %xmm15
	mulsd	%xmm12, %xmm15
	movsd	32(%rcx), %xmm0
	mulsd	%xmm12, %xmm0

	# Flux diffs
	movsd	0(%r9), %xmm1
	movsd	0(%r11), %xmm2
	subsd	%xmm2, %xmm1
	movsd	8(%r9), %xmm2
	movsd	8(%r11), %xmm3
	subsd	%xmm3, %xmm2
	movsd	16(%r9), %xmm3
	movsd	16(%r11), %xmm4
	subsd	%xmm4, %xmm3
	movsd	24(%r9), %xmm4
	movsd	24(%r11), %xmm5
	subsd	%xmm5, %xmm4
	movsd	32(%r9), %xmm5
	movsd	32(%r11), %xmm6
	subsd	%xmm6, %xmm5

	# Load factor
	movsd	16(%rsp), %xmm16

	# new_mass = c1*rho0 + c2*rho1 - factor*fmass_diff
	# Need rho0 and rho1 separately. Reload.
	movsd	0(%rbx), %xmm17
	movsd	0(%rcx), %xmm18

	mulsd	%xmm17, %xmm2
	mulsd	%xmm18, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm16, %xmm1
	subsd	%xmm1, %xmm2     # new_mass in xmm2

	# Clamp
	comisd	%xmm5, %xmm2
	jnl	.Lmass_ok
	movsd	%xmm5, %xmm2
.Lmass_ok:

	# new_mx = c1*mx0 + c2*mx1 - factor*fmx_diff
	mulsd	%xmm8, %xmm2
	# Oops, I overwrote new_mass. Let me store it first.

	# This is getting really messy. Let me just write it all at once properly in the final answer.

	addq	$16, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size spark_rkupdate, .-spark_rkupdate
