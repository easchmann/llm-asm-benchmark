	.text
	.p2align 4
	.globl spark_shockdetect
	.type spark_shockdetect, @function
spark_shockdetect:
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	movq	%rdi, %r10		# iteration countdown
	movq	%rsi, %r8		# base of left neighbor, cell i-1
	movq	%rdx, %r9		# current shock element

.Lcell_loop:
	movsd	.Ldbl_max(%rip), %xmm4	# minp
	movsd	.Ldbl_max(%rip), %xmm5	# minc
	movq	%r8, %rax
	movl	$3, %r11d

.Lneighbor_loop:
	# Update minp with this cell's pressure.
	movsd	32(%rax), %xmm1
	minsd	%xmm1, %xmm4

	# c = sqrt(gamma * pressure / (density > tiny ? density : tiny))
	movsd	(%rax), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	40(%rax), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3
	sqrtsd	%xmm3, %xmm3

	# Update minc.
	minsd	%xmm3, %xmm5

	addq	$56, %rax
	decl	%r11d
	jne	.Lneighbor_loop

	# divv = 0.5 * (velocity_x[i+1] - velocity_x[i-1])
	movsd	120(%r8), %xmm1
	subsd	8(%r8), %xmm1
	mulsd	.Lhalf(%rip), %xmm1

	# gradp = abs(0.5 * (pressure[i+1] - pressure[i-1]))
	movsd	144(%r8), %xmm2
	subsd	32(%r8), %xmm2
	mulsd	.Lhalf(%rip), %xmm2
	andpd	.Labs_mask(%rip), %xmm2

	# First condition: gradp >= 0.5 * minp.
	movsd	.Lhalf(%rip), %xmm3
	mulsd	%xmm4, %xmm3
	ucomisd	%xmm3, %xmm2
	jb	.Lnot_shock

	# Second condition: -(0.1 * minc) >= divv.
	movsd	.Lpoint_one(%rip), %xmm4
	mulsd	%xmm5, %xmm4
	xorpd	.Lsign_mask(%rip), %xmm4
	ucomisd	%xmm1, %xmm4
	jb	.Lnot_shock

	movq	$1, (%r9)
	jmp	.Ladvance

.Lnot_shock:
	movq	$0, (%r9)

.Ladvance:
	addq	$56, %r8
	addq	$8, %r9
	decq	%r10
	jne	.Lcell_loop

	ret
	.size spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.p2align 3
.Ldbl_max:
	.quad	0x7fefffffffffffff
.Lhalf:
	.quad	0x3fe0000000000000
.Lpoint_one:
	.quad	0x3fb999999999999a

	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lsign_mask:
	.quad	0x8000000000000000
	.quad	0x8000000000000000

	.section .note.GNU-stack,"",@progbits
