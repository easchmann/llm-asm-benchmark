	.text
	.globl spark_flattening
	.type spark_flattening, @function
spark_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rax
	subq	$48, %rsp		# space for 3 local double slots (24 bytes) + alignment

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r14		# r14 = q
	movq	%rdx, %r15		# r15 = flat

	cmpq	$0, %r12
	jle	.Lret

	movq	$0, %rcx		# i

.Lloop:
	# 7*i
	movq	%rcx, %r11
	imulq	$7, %r11

	# === Compute f_{i-1} ===
	# base = q + 7*i + 14
	leaq	14(%r14, %r11), %rbx
	movsd	-10(%rbx), %xmm0	# p_{j-2}
	movsd	-3(%rbx), %xmm1		# p_{j-1}
	movsd	4(%rbx), %xmm2		# p_j
	movsd	11(%rbx), %xmm3		# p_{j+1}
	movsd	18(%rbx), %xmm4		# p_{j+2}
	movsd	-6(%rbx), %xmm5		# u_{j-1}
	movsd	8(%rbx), %xmm6		# u_{j+1}
	movsd	5(%rbx), %xmm7		# gamma_j

	movsd	%xmm1, %xmm8
	subsd	%xmm3, %xmm8
	andpd	.Lmask, %xmm8
	movsd	%xmm8, %xmm9		# Delta_p

	movsd	%xmm0, %xmm10
	subsd	%xmm4, %xmm10
	andpd	.Lmask, %xmm10
	maxsd	.Leta, %xmm10		# denom_b

	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11		# b_j

	movsd	%xmm7, %xmm12
	mulsd	%xmm2, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13		# Z_j

	movsd	.Lc85, %xmm14
	subsd	%xmm11, %xmm14
	divsd	.Lc10, %xmm14
	maxsd	.Lzero, %xmm14
	minsd	.Lone, %xmm14		# a_j

	ucomisd	%xmm5, %xmm6
	jae	.Lf_im1_no
	movsd	.Lc75, %xmm15
	subsd	%xmm13, %xmm15
	divsd	.Lc50, %xmm15
	minsd	.Lone, %xmm15
	maxsd	%xmm14, %xmm15		# f_{i-1}
	jmp	.Ldone_im1
.Lf_im1_no:
	movsd	.Lone, %xmm15
.Ldone_im1:
	movsd	%xmm15, -8(%rbp)	# store f_{i-1}

	# === Compute f_i ===
	# base = q + 7*i + 21
	leaq	21(%r14, %r11), %rbx
	movsd	-10(%rbx), %xmm0
	movsd	-3(%rbx), %xmm1
	movsd	4(%rbx), %xmm2
	movsd	11(%rbx), %xmm3
	movsd	18(%rbx), %xmm4
	movsd	-6(%rbx), %xmm5
	movsd	8(%rbx), %xmm6
	movsd	5(%rbx), %xmm7

	movsd	%xmm1, %xmm8
	subsd	%xmm3, %xmm8
	andpd	.Lmask, %xmm8
	movsd	%xmm8, %xmm9

	movsd	%xmm0, %xmm10
	subsd	%xmm4, %xmm10
	andpd	.Lmask, %xmm10
	maxsd	.Leta, %xmm10

	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11

	movsd	%xmm7, %xmm12
	mulsd	%xmm2, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13

	movsd	.Lc85, %xmm14
	subsd	%xmm11, %xmm14
	divsd	.Lc10, %xmm14
	maxsd	.Lzero, %xmm14
	minsd	.Lone, %xmm14

	ucomisd	%xmm5, %xmm6
	jae	.Lf_i_no
	movsd	.Lc75, %xmm15
	subsd	%xmm13, %xmm15
	divsd	.Lc50, %xmm15
	minsd	.Lone, %xmm15
	maxsd	%xmm14, %xmm15
	jmp	.Ldone_i
.Lf_i_no:
	movsd	.Lone, %xmm15
.Ldone_i:
	movsd	%xmm15, -16(%rbp)	# store f_i

	# === Compute f_{i+1} ===
	# base = q + 7*i + 28
	leaq	28(%r14, %r11), %rbx
	movsd	-10(%rbx), %xmm0
	movsd	-3(%rbx), %xmm1
	movsd	4(%rbx), %xmm2
	movsd	11(%rbx), %xmm3
	movsd	18(%rbx), %xmm4
	movsd	-6(%rbx), %xmm5
	movsd	8(%rbx), %xmm6
	movsd	5(%rbx), %xmm7

	movsd	%xmm1, %xmm8
	subsd	%xmm3, %xmm8
	andpd	.Lmask, %xmm8
	movsd	%xmm8, %xmm9

	movsd	%xmm0, %xmm10
	subsd	%xmm4, %xmm10
	andpd	.Lmask, %xmm10
	maxsd	.Leta, %xmm10

	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11

	movsd	%xmm7, %xmm12
	mulsd	%xmm2, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13

	movsd	.Lc85, %xmm14
	subsd	%xmm11, %xmm14
	divsd	.Lc10, %xmm14
	maxsd	.Lzero, %xmm14
	minsd	.Lone, %xmm14

	ucomisd	%xmm5, %xmm6
	jae	.Lf_ip1_no
	movsd	.Lc75, %xmm15
	subsd	%xmm13, %xmm15
	divsd	.Lc50, %xmm15
	minsd	.Lone, %xmm15
	maxsd	%xmm14, %xmm15
	jmp	.Ldone_ip1
.Lf_ip1_no:
	movsd	.Lone, %xmm15
.Ldone_ip1:

	# flat[i] = min(f_{i-1}, f_i, f_{i+1})
	# f_{i-1} is at -8(%rbp), f_i at -16(%rbp), f_{i+1} in xmm15
	movsd	-8(%rbp), %xmm0
	movsd	-16(%rbp), %xmm1
	minsd	%xmm0, %xmm1		# min(f_{i-1}, f_i)
	minsd	%xmm15, %xmm1		# min(min(f_{i-1},f_i), f_{i+1})

	movq	%rcx, %rax
	movsd	%xmm1, 8(%r15, %rax, 8)

	# i++
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lloop

.Lret:
	addq	$48, %rsp
	popq	%rax
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .rodata
	.align 8
.Leta:		.double	1e-99
.Lc85:		.double	0.85
.Lc75:		.double	0.75
.Lc25:		.double	0.25
.Lone:		.double	1.0
.Lzero:		.double	0.0
.Lc10:		.double	0.10
.Lc50:		.double	0.50
.Lmask:		.quad		0x7FFFFFFFFFFFFFFF
		.quad		0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack, "", @progbits
