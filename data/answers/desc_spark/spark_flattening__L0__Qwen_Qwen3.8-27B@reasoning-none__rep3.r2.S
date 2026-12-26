	.text
	.globl spark_flattening
	.type spark_flattening, @function
	.align 16

	# Constants
	.align 8
.Lc_0_85:	.quad	0x3FA0000000000000
	.align 8
.Lc_0_75:	.quad	0x3FE5555555555555
	.align 8
.Lc_1e_99:	.quad	0x000F9E52C337B9F2
	.align 8
.Lc_1_0:	.quad	0x3FF0000000000000
	.align 8
.Lc_0_0:	.quad	0x0000000000000000
	.align 8
.Lc_10:	.quad	0x4024000000000000
	.align 8
.Lc_2:	.quad	0x4000000000000000
	.align 8
.Lc_neg1:	.quad	0xBFF0000000000000

spark_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r14		# r14 = flat

	movq	$0, %rax		# rax = i

	# Load constants
	movsd	.Lc_0_85(%rip), %xmm15
	movsd	.Lc_0_75(%rip), %xmm14
	movsd	.Lc_1e_99(%rip), %xmm13
	movsd	.Lc_1_0(%rip), %xmm12
	movsd	.Lc_0_0(%rip), %xmm11
	movsd	.Lc_10(%rip), %xmm10
	movsd	.Lc_2(%rip), %xmm9
	movsd	.Lc_neg1(%rip), %xmm8

.Louter:
	cmpq	%r12, %rax
	je	.Ldone

	movsd	.Lc_1_0(%rip), %xmm7		# m = 1.0

	movq	%rax, %rcx
	subq	$1, %rcx		# rcx = ii = i - 1

.Linner:
	# r8 = 7 * ii
	movq	%rcx, %r8
	imulq	$7, %r8

	# r9 = &q[7*ii]
	lea	(%r13, %r8), %r9

	# dp = q[7*ii+32] - q[7*ii+18]
	movapd	32(%r9), %xmm0
	movapd	18(%r9), %xmm1
	subsd	%xmm1, %xmm0			# xmm0 = dp

	# dp2 = q[7*ii+39] - q[7*ii+11]
	movapd	39(%r9), %xmm2
	movapd	11(%r9), %xmm3
	subsd	%xmm3, %xmm2			# xmm2 = dp2

	# ad = |dp|
	movsd	%xmm0, %xmm4
	ucomisd	%xmm11, %xmm0
	movsd	%xmm0, %xmm5
	mulsd	%xmm8, %xmm5			# xmm5 = -dp
	cmovbl	%xmm5, %xmm4			# xmm4 = ad

	# ad2 = |dp2|
	movsd	%xmm2, %xmm5
	ucomisd	%xmm11, %xmm2
	movsd	%xmm2, %xmm6
	mulsd	%xmm8, %xmm6			# xmm6 = -dp2
	cmovbl	%xmm6, %xmm5			# xmm5 = ad2

	# denom = max(ad2, 1e-99)
	ucomisd	%xmm13, %xmm5
	cmovb	%xmm13, %xmm5			# xmm5 = denom

	# beta = ad / denom
	movsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6			# xmm6 = beta

	# z = ad / (q[7*ii+26] * q[7*ii+25])
	movapd	25(%r9), %xmm1
	movapd	26(%r9), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm3, %xmm4			# xmm4 = z

	# f = (0.85 - beta) / 0.10
	movsd	%xmm15, %xmm1
	subsd	%xmm6, %xmm1
	movsd	%xmm10, %xmm3
	divsd	%xmm3, %xmm1			# xmm1 = f

	# Clamp f to [0, 1]
	movsd	.Lc_1_0(%rip), %xmm3
	ucomisd	%xmm3, %xmm1
	cmovna	%xmm3, %xmm1
	movsd	.Lc_0_0(%rip), %xmm3
	ucomisd	%xmm3, %xmm1
	cmovb	%xmm3, %xmm1

	# VELX check
	movapd	15(%r9), %xmm2		# Q(ii-1,VELX)
	movapd	29(%r9), %xmm3		# Q(ii+1,VELX)

	ucomisd	%xmm2, %xmm3
	jb	.Lcond_true
	movsd	.Lc_1_0(%rip), %xmm1
	jmp	.Lafter

.Lcond_true:
	# fz = (0.75 - z) / 0.50
	movsd	%xmm14, %xmm2
	subsd	%xmm4, %xmm2
	movsd	%xmm9, %xmm3
	mulsd	%xmm3, %xmm2			# xmm2 = fz

	# Clamp fz to [0, 1]
	movsd	.Lc_1_0(%rip), %xmm3
	ucomisd	%xmm3, %xmm2
	cmovna	%xmm3, %xmm2
	movsd	.Lc_0_0(%rip), %xmm3
	ucomisd	%xmm3, %xmm2
	cmovb	%xmm3, %xmm2

	# f = min(f, fz)
	ucomisd	%xmm2, %xmm1
	cmovae	%xmm2, %xmm1			# xmm1 = min(f, fz)

.Lafter:
	# m = min(m, f)
	ucomisd	%xmm1, %xmm7
	cmovae	%xmm1, %xmm7			# xmm7 = m

	# Next ii
	addq	$1, %rcx
	cmpq	%rax, %rcx
	ble	.Linner		# continue if ii <= i (we need ii up to i+1, so ii < i+1)

	# Store m to flat[i]
	movapd	%xmm7, 0(%r14, %rax, 8)

	incq	%rax
	jmp	.Louter

.Ldone:
	popl	%r11
	popl	%r10
	popl	%r9
	popl	%r8
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbp
	ret

	.size spark_flattening, .-spark_flattening
	.section .note.GNU-stack,"",@progbits
