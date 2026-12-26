	.text
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	# Save the two floors; all vector registers are caller-saved under SysV.
	subq	$16, %rsp
	movsd	%xmm0, 0(%rsp)		# smalldens
	movsd	%xmm1, 8(%rsp)		# smallpres

	# rsi = q stencil base, rdx = flat[i], rcx = qm cell, r8 = qp cell.
	xorl	%r9d, %r9d		# cell index i

.Lcell_loop:
	xorl	%eax, %eax		# byte offset of variable within a cell

.Lvariable_loop:
	# xmm2 ... xmm6 = s0 ... s4.
	movsd	  0(%rsi,%rax,1), %xmm2
	movsd	 56(%rsi,%rax,1), %xmm3
	movsd	112(%rsi,%rax,1), %xmm4
	movsd	168(%rsi,%rax,1), %xmm5
	movsd	224(%rsi,%rax,1), %xmm6

	# b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2.
	movsd	%xmm2, %xmm7
	movsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm14
	subsd	%xmm14, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LC_13_12(%rip), %xmm7

	movsd	%xmm2, %xmm15
	movsd	%xmm3, %xmm14
	mulsd	.LC_four(%rip), %xmm14
	subsd	%xmm14, %xmm15
	movsd	%xmm4, %xmm14
	mulsd	.LC_three(%rip), %xmm14
	addsd	%xmm14, %xmm15
	mulsd	%xmm15, %xmm15
	mulsd	.LC_quarter(%rip), %xmm15
	addsd	%xmm15, %xmm7

	# b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2.
	movsd	%xmm3, %xmm8
	movsd	%xmm4, %xmm14
	addsd	%xmm14, %xmm14
	subsd	%xmm14, %xmm8
	addsd	%xmm5, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.LC_13_12(%rip), %xmm8

	movsd	%xmm3, %xmm15
	subsd	%xmm5, %xmm15
	mulsd	%xmm15, %xmm15
	mulsd	.LC_quarter(%rip), %xmm15
	addsd	%xmm15, %xmm8

	# b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2.
	movsd	%xmm4, %xmm9
	movsd	%xmm5, %xmm14
	addsd	%xmm14, %xmm14
	subsd	%xmm14, %xmm9
	addsd	%xmm6, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.LC_13_12(%rip), %xmm9

	movsd	%xmm4, %xmm15
	mulsd	.LC_three(%rip), %xmm15
	movsd	%xmm5, %xmm14
	mulsd	.LC_four(%rip), %xmm14
	subsd	%xmm14, %xmm15
	addsd	%xmm6, %xmm15
	mulsd	%xmm15, %xmm15
	mulsd	.LC_quarter(%rip), %xmm15
	addsd	%xmm15, %xmm9

	# tau = abs(b1-b3).
	movsd	%xmm7, %xmm10
	subsd	%xmm9, %xmm10
	andpd	.LC_abs_mask(%rip), %xmm10

	# c1 = 1 + tau/(b1+1e-36).
	movsd	.LC_one(%rip), %xmm11
	movsd	%xmm10, %xmm14
	movsd	%xmm7, %xmm15
	addsd	.LC_eps(%rip), %xmm15
	divsd	%xmm15, %xmm14
	addsd	%xmm14, %xmm11

	# c2 = 1 + tau/(b2+1e-36).
	movsd	.LC_one(%rip), %xmm12
	movsd	%xmm10, %xmm14
	movsd	%xmm8, %xmm15
	addsd	.LC_eps(%rip), %xmm15
	divsd	%xmm15, %xmm14
	addsd	%xmm14, %xmm12

	# c3 = 1 + tau/(b3+1e-36).
	movsd	.LC_one(%rip), %xmm13
	movsd	%xmm10, %xmm14
	movsd	%xmm9, %xmm15
	addsd	.LC_eps(%rip), %xmm15
	divsd	%xmm15, %xmm14
	addsd	%xmm14, %xmm13

	# Right candidate 1, without its common factor of 1/6:
	# 2*s0 - 7*s1 + 11*s2.
	movsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm7
	movsd	%xmm3, %xmm14
	mulsd	.LC_seven(%rip), %xmm14
	subsd	%xmm14, %xmm7
	movsd	%xmm4, %xmm14
	mulsd	.LC_eleven(%rip), %xmm14
	addsd	%xmm14, %xmm7

	# Right candidate 2: -s1 + 5*s2 + 2*s3.
	movsd	%xmm4, %xmm8
	mulsd	.LC_five(%rip), %xmm8
	movsd	%xmm5, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm8
	subsd	%xmm3, %xmm8

	# Right candidate 3: 2*s2 + 5*s3 - s4.
	movsd	%xmm4, %xmm9
	addsd	%xmm9, %xmm9
	movsd	%xmm5, %xmm14
	mulsd	.LC_five(%rip), %xmm14
	addsd	%xmm14, %xmm9
	subsd	%xmm6, %xmm9

	# xmm10 = 6*(0.1*c1 + 0.6*c2 + 0.3*c3).
	movsd	%xmm11, %xmm10
	mulsd	.LC_w10(%rip), %xmm10
	movsd	%xmm12, %xmm14
	mulsd	.LC_w60(%rip), %xmm14
	addsd	%xmm14, %xmm10
	movsd	%xmm13, %xmm14
	mulsd	.LC_w30(%rip), %xmm14
	addsd	%xmm14, %xmm10
	mulsd	.LC_six(%rip), %xmm10

	# Form the weighted right-face value.
	mulsd	%xmm11, %xmm7
	mulsd	.LC_w10(%rip), %xmm7
	mulsd	%xmm12, %xmm8
	mulsd	.LC_w60(%rip), %xmm8
	mulsd	%xmm13, %xmm9
	mulsd	.LC_w30(%rip), %xmm9
	addsd	%xmm8, %xmm7
	addsd	%xmm9, %xmm7
	divsd	%xmm10, %xmm7
	movsd	%xmm7, %xmm0		# save right-face value

	# Left candidate 1: -s0 + 5*s1 + 2*s2.
	movsd	%xmm3, %xmm7
	mulsd	.LC_five(%rip), %xmm7
	movsd	%xmm4, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm7
	subsd	%xmm2, %xmm7

	# Left candidate 2: 2*s1 + 5*s2 - s3.
	movsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm8
	movsd	%xmm4, %xmm14
	mulsd	.LC_five(%rip), %xmm14
	addsd	%xmm14, %xmm8
	subsd	%xmm5, %xmm8

	# Left candidate 3: 11*s2 - 7*s3 + 2*s4.
	movsd	%xmm4, %xmm9
	mulsd	.LC_eleven(%rip), %xmm9
	movsd	%xmm5, %xmm14
	mulsd	.LC_seven(%rip), %xmm14
	subsd	%xmm14, %xmm9
	movsd	%xmm6, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm9

	# xmm10 = 6*(0.3*c1 + 0.6*c2 + 0.1*c3).
	movsd	%xmm11, %xmm10
	mulsd	.LC_w30(%rip), %xmm10
	movsd	%xmm12, %xmm14
	mulsd	.LC_w60(%rip), %xmm14
	addsd	%xmm14, %xmm10
	movsd	%xmm13, %xmm14
	mulsd	.LC_w10(%rip), %xmm14
	addsd	%xmm14, %xmm10
	mulsd	.LC_six(%rip), %xmm10

	# Form the weighted left-face value.
	mulsd	%xmm11, %xmm7
	mulsd	.LC_w30(%rip), %xmm7
	mulsd	%xmm12, %xmm8
	mulsd	.LC_w60(%rip), %xmm8
	mulsd	%xmm13, %xmm9
	mulsd	.LC_w10(%rip), %xmm9
	addsd	%xmm8, %xmm7
	addsd	%xmm9, %xmm7
	divsd	%xmm10, %xmm7

	# Mix both faces with s2 using flat[i].
	movsd	(%rdx), %xmm14		# f
	movsd	.LC_one(%rip), %xmm15
	subsd	%xmm14, %xmm15		# 1-f

	movsd	%xmm4, %xmm8
	mulsd	%xmm15, %xmm8
	mulsd	%xmm14, %xmm0
	addsd	%xmm8, %xmm0		# mixed right face

	movsd	%xmm4, %xmm8
	mulsd	%xmm15, %xmm8
	mulsd	%xmm14, %xmm7
	addsd	%xmm8, %xmm7		# mixed left face

	# Keep the faces only when (right-s2)*(s2-left) > 0.
	movsd	%xmm0, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm4, %xmm9
	subsd	%xmm7, %xmm9
	mulsd	%xmm9, %xmm8
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm8
	ja	.Lstore_faces
	movsd	%xmm4, %xmm0
	movsd	%xmm4, %xmm7

.Lstore_faces:
	movsd	%xmm7, (%rcx,%rax,1)	# qm: left face
	movsd	%xmm0, (%r8,%rax,1)	# qp: right face

	addq	$8, %rax
	cmpq	$56, %rax
	jne	.Lvariable_loop

	# Density floors on both faces.
	movsd	(%rcx), %xmm0
	maxsd	0(%rsp), %xmm0
	movsd	%xmm0, (%rcx)
	movsd	(%r8), %xmm0
	maxsd	0(%rsp), %xmm0
	movsd	%xmm0, (%r8)

	# Pressure floors on both faces (variable 4, byte offset 32).
	movsd	32(%rcx), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 32(%rcx)
	movsd	32(%r8), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 32(%r8)

	addq	$56, %rsi
	addq	$56, %rcx
	addq	$56, %r8
	addq	$8, %rdx
	incq	%r9
	cmpq	%rdi, %r9
	jne	.Lcell_loop

	addq	$16, %rsp
	ret
	.size spark_weno, .-spark_weno

	.section .rodata
	.p2align 3
.LC_13_12:
	.double	1.0833333333333333
.LC_four:
	.double	4.0
.LC_three:
	.double	3.0
.LC_quarter:
	.double	0.25
.LC_one:
	.double	1.0
.LC_eps:
	.double	1.0e-36
.LC_seven:
	.double	7.0
.LC_eleven:
	.double	11.0
.LC_five:
	.double	5.0
.LC_w10:
	.double	0.1
.LC_w60:
	.double	0.6
.LC_w30:
	.double	0.3
.LC_six:
	.double	6.0

	.p2align 4
.LC_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
