	.text
	.globl	spark_weno
	.type	spark_weno, @function
	.p2align 4
spark_weno:
	# Preserve the two scalar floating-point arguments.
	movapd	%xmm0, %xmm14		# smalldens
	movapd	%xmm1, %xmm15		# smallpres

	movq	%rsi, %r9		# current q stencil base
	movq	%rdx, %r10		# current flat element
	movq	%rcx, %r11		# current qm cell
					# r8 is the current qp cell

.Lcell_loop:
	movsd	(%r10), %xmm7		# f = flat[i]
	xorl	%eax, %eax		# byte offset of variable within cell

.Lvariable_loop:
	# Stencil values: a=q_{i-2}, b=q_{i-1}, c=q_i,
	#                 d=q_{i+1}, e=q_{i+2}.
	movsd	  0(%r9,%rax,1), %xmm2	# a
	movsd	 56(%r9,%rax,1), %xmm3	# b
	movsd	112(%r9,%rax,1), %xmm4	# c
	movsd	168(%r9,%rax,1), %xmm5	# d
	movsd	224(%r9,%rax,1), %xmm6	# e

	# beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2.
	movapd	%xmm2, %xmm8
	movapd	%xmm3, %xmm0
	addsd	%xmm0, %xmm0
	subsd	%xmm0, %xmm8
	addsd	%xmm4, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.Lc13_12(%rip), %xmm8

	movapd	%xmm2, %xmm1
	movapd	%xmm3, %xmm0
	addsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm0
	subsd	%xmm0, %xmm1
	movapd	%xmm4, %xmm0
	addsd	%xmm4, %xmm0
	addsd	%xmm4, %xmm0
	addsd	%xmm0, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.Lquarter(%rip), %xmm1
	addsd	%xmm1, %xmm8

	# beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2.
	movapd	%xmm3, %xmm9
	movapd	%xmm4, %xmm0
	addsd	%xmm0, %xmm0
	subsd	%xmm0, %xmm9
	addsd	%xmm5, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.Lc13_12(%rip), %xmm9

	movapd	%xmm3, %xmm1
	subsd	%xmm5, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.Lquarter(%rip), %xmm1
	addsd	%xmm1, %xmm9

	# beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2.
	movapd	%xmm4, %xmm10
	movapd	%xmm5, %xmm0
	addsd	%xmm0, %xmm0
	subsd	%xmm0, %xmm10
	addsd	%xmm6, %xmm10
	mulsd	%xmm10, %xmm10
	mulsd	.Lc13_12(%rip), %xmm10

	movapd	%xmm4, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm4, %xmm1
	movapd	%xmm5, %xmm0
	addsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm0
	subsd	%xmm0, %xmm1
	addsd	%xmm6, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.Lquarter(%rip), %xmm1
	addsd	%xmm1, %xmm10

	# tau5 = abs(beta1-beta3).
	movapd	%xmm8, %xmm11
	subsd	%xmm10, %xmm11
	andpd	.Labs_mask(%rip), %xmm11

	# r_k = 1 + tau5/(beta_k+eps).
	movapd	%xmm8, %xmm1
	addsd	.Leps(%rip), %xmm1
	movapd	%xmm11, %xmm12
	divsd	%xmm1, %xmm12
	addsd	.Lone(%rip), %xmm12	# r1

	movapd	%xmm9, %xmm1
	addsd	.Leps(%rip), %xmm1
	movapd	%xmm11, %xmm13
	divsd	%xmm1, %xmm13
	addsd	.Lone(%rip), %xmm13	# r2

	movapd	%xmm10, %xmm1
	addsd	.Leps(%rip), %xmm1
	movapd	%xmm11, %xmm0
	divsd	%xmm1, %xmm0
	addsd	.Lone(%rip), %xmm0	# r3

	# Right-face reconstruction.  Accumulate the weighted numerator
	# and denominator directly, avoiding separate normalized weights.

	# k=1: weight 0.1*r1, P1 = a/3 - 7b/6 + 11c/6.
	movapd	%xmm12, %xmm9
	mulsd	.Lg01(%rip), %xmm9
	movapd	%xmm9, %xmm10		# denominator

	movapd	%xmm2, %xmm1
	mulsd	.Lc1_3(%rip), %xmm1
	movapd	%xmm3, %xmm11
	mulsd	.Lc7_6(%rip), %xmm11
	subsd	%xmm11, %xmm1
	movapd	%xmm4, %xmm11
	mulsd	.Lc11_6(%rip), %xmm11
	addsd	%xmm11, %xmm1
	mulsd	%xmm9, %xmm1
	movapd	%xmm1, %xmm8		# numerator

	# k=2: weight 0.6*r2, P2 = -b/6 + 5c/6 + d/3.
	movapd	%xmm13, %xmm9
	mulsd	.Lg06(%rip), %xmm9
	addsd	%xmm9, %xmm10

	movapd	%xmm4, %xmm1
	mulsd	.Lc5_6(%rip), %xmm1
	movapd	%xmm3, %xmm11
	mulsd	.Lc1_6(%rip), %xmm11
	subsd	%xmm11, %xmm1
	movapd	%xmm5, %xmm11
	mulsd	.Lc1_3(%rip), %xmm11
	addsd	%xmm11, %xmm1
	mulsd	%xmm9, %xmm1
	addsd	%xmm1, %xmm8

	# k=3: weight 0.3*r3, P3 = c/3 + 5d/6 - e/6.
	movapd	%xmm0, %xmm9
	mulsd	.Lg03(%rip), %xmm9
	addsd	%xmm9, %xmm10

	movapd	%xmm4, %xmm1
	mulsd	.Lc1_3(%rip), %xmm1
	movapd	%xmm5, %xmm11
	mulsd	.Lc5_6(%rip), %xmm11
	addsd	%xmm11, %xmm1
	movapd	%xmm6, %xmm11
	mulsd	.Lc1_6(%rip), %xmm11
	subsd	%xmm11, %xmm1
	mulsd	%xmm9, %xmm1
	addsd	%xmm1, %xmm8

	divsd	%xmm10, %xmm8		# WENO-Z right-face value

	# Left-face reconstruction.

	# k=1: weight 0.3*r1, M1 = -a/6 + 5b/6 + c/3.
	movapd	%xmm12, %xmm9
	mulsd	.Lg03(%rip), %xmm9
	movapd	%xmm9, %xmm10		# denominator

	movapd	%xmm3, %xmm1
	mulsd	.Lc5_6(%rip), %xmm1
	movapd	%xmm2, %xmm11
	mulsd	.Lc1_6(%rip), %xmm11
	subsd	%xmm11, %xmm1
	movapd	%xmm4, %xmm11
	mulsd	.Lc1_3(%rip), %xmm11
	addsd	%xmm11, %xmm1
	mulsd	%xmm9, %xmm1
	movapd	%xmm1, %xmm11		# numerator

	# k=2: weight 0.6*r2, M2 = b/3 + 5c/6 - d/6.
	movapd	%xmm13, %xmm9
	mulsd	.Lg06(%rip), %xmm9
	addsd	%xmm9, %xmm10

	movapd	%xmm3, %xmm1
	mulsd	.Lc1_3(%rip), %xmm1
	movapd	%xmm4, %xmm12
	mulsd	.Lc5_6(%rip), %xmm12
	addsd	%xmm12, %xmm1
	movapd	%xmm5, %xmm12
	mulsd	.Lc1_6(%rip), %xmm12
	subsd	%xmm12, %xmm1
	mulsd	%xmm9, %xmm1
	addsd	%xmm1, %xmm11

	# k=3: weight 0.1*r3, M3 = 11c/6 - 7d/6 + e/3.
	movapd	%xmm0, %xmm9
	mulsd	.Lg01(%rip), %xmm9
	addsd	%xmm9, %xmm10

	movapd	%xmm4, %xmm1
	mulsd	.Lc11_6(%rip), %xmm1
	movapd	%xmm5, %xmm12
	mulsd	.Lc7_6(%rip), %xmm12
	subsd	%xmm12, %xmm1
	movapd	%xmm6, %xmm12
	mulsd	.Lc1_3(%rip), %xmm12
	addsd	%xmm12, %xmm1
	mulsd	%xmm9, %xmm1
	addsd	%xmm1, %xmm11

	divsd	%xmm10, %xmm11		# WENO-Z left-face value

	# Apply flattening: u = c + f*(u-c).
	subsd	%xmm4, %xmm8
	mulsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8		# u+

	subsd	%xmm4, %xmm11
	mulsd	%xmm7, %xmm11
	addsd	%xmm4, %xmm11		# u-

	# If (u+ - c)*(c - u-) <= 0, use c at both faces.
	movapd	%xmm8, %xmm1
	subsd	%xmm4, %xmm1
	movapd	%xmm4, %xmm9
	subsd	%xmm11, %xmm9
	mulsd	%xmm9, %xmm1
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm1
	jp	.Lstore_values		# Match a false unordered <= comparison.
	jbe	.Lflatten_values

.Lstore_values:
	movsd	%xmm11, (%r11,%rax,1)	# qm: u-
	movsd	%xmm8, (%r8,%rax,1)	# qp: u+
	jmp	.Lvalue_done

.Lflatten_values:
	movsd	%xmm4, (%r11,%rax,1)
	movsd	%xmm4, (%r8,%rax,1)

.Lvalue_done:
	addq	$8, %rax
	cmpq	$56, %rax
	jb	.Lvariable_loop

	# Clamp density (variable 0) and pressure (variable 4).
	movsd	0(%r11), %xmm1
	maxsd	%xmm14, %xmm1
	movsd	%xmm1, 0(%r11)
	movsd	0(%r8), %xmm1
	maxsd	%xmm14, %xmm1
	movsd	%xmm1, 0(%r8)

	movsd	32(%r11), %xmm1
	maxsd	%xmm15, %xmm1
	movsd	%xmm1, 32(%r11)
	movsd	32(%r8), %xmm1
	maxsd	%xmm15, %xmm1
	movsd	%xmm1, 32(%r8)

	addq	$56, %r9
	addq	$8, %r10
	addq	$56, %r11
	addq	$56, %r8
	decq	%rdi
	jne	.Lcell_loop

	ret
	.size	spark_weno, .-spark_weno

	.section	.rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lone:
	.double	1.0
.Leps:
	.double	1.0e-36
.Lquarter:
	.double	0.25
.Lc13_12:
	.double	1.083333333333333333333333333333
.Lc1_3:
	.double	0.333333333333333333333333333333
.Lc1_6:
	.double	0.166666666666666666666666666667
.Lc5_6:
	.double	0.833333333333333333333333333333
.Lc7_6:
	.double	1.166666666666666666666666666667
.Lc11_6:
	.double	1.833333333333333333333333333333
.Lg01:
	.double	0.1
.Lg03:
	.double	0.3
.Lg06:
	.double	0.6

	.section	.note.GNU-stack,"",@progbits
