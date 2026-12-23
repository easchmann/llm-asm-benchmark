	.section .rodata
	.p2align 3
.LC_half:
	.double	0.5
.LC_neg_tenth:
	.double	-0.1

	.text
	.p2align 4
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	movapd	%xmm0, %xmm15		# Preserve tiny.
	movabsq	$0x7fffffffffffffff, %rax
	movq	%rax, %xmm14		# Low-double absolute-value mask.

	# Compute c_{-1}.
	movsd	40(%rsi), %xmm1		# gamma
	mulsd	32(%rsi), %xmm1		# gamma * p
	movsd	0(%rsi), %xmm3		# rho
	maxsd	%xmm15, %xmm3		# max(rho, tiny)
	divsd	%xmm3, %xmm1
	sqrtsd	%xmm1, %xmm1

	# Compute c_0.  Cell 0 begins 56 bytes after cell -1.
	movsd	96(%rsi), %xmm2
	mulsd	88(%rsi), %xmm2
	movsd	56(%rsi), %xmm3
	maxsd	%xmm15, %xmm3
	divsd	%xmm3, %xmm2
	sqrtsd	%xmm2, %xmm2

	movq	%rsi, %r8		# Address of cell i-1.
	xorl	%ecx, %ecx		# i = 0

.Lloop:
	# Compute c_{i+1}; the right cell is 112 bytes from the left cell.
	movsd	152(%r8), %xmm3
	mulsd	144(%r8), %xmm3
	movsd	112(%r8), %xmm4
	maxsd	%xmm15, %xmm4
	divsd	%xmm4, %xmm3
	sqrtsd	%xmm3, %xmm3

	# xmm4 = min(c_{i-1}, c_i, c_{i+1}).
	movapd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4

	# xmm5 = 0.5 * min(p_{i-1}, p_i, p_{i+1}).
	movsd	32(%r8), %xmm5
	minsd	88(%r8), %xmm5
	minsd	144(%r8), %xmm5
	mulsd	.LC_half(%rip), %xmm5

	# xmm6 = abs(0.5 * (p_{i+1} - p_{i-1})).
	movsd	144(%r8), %xmm6
	subsd	32(%r8), %xmm6
	mulsd	.LC_half(%rip), %xmm6
	andpd	%xmm14, %xmm6

	# xmm7 = 0.5 * (u_{i+1} - u_{i-1}).
	movsd	120(%r8), %xmm7
	subsd	8(%r8), %xmm7
	mulsd	.LC_half(%rip), %xmm7

	# xmm4 = -0.1 * c_min.
	mulsd	.LC_neg_tenth(%rip), %xmm4

	xorl	%eax, %eax

	# Require G >= 0.5*p_min.  Unordered comparisons fail as well.
	ucomisd	%xmm5, %xmm6
	jb	.Lstore

	# Comparing (-0.1*c_min) with D, require the former >= D.
	ucomisd	%xmm7, %xmm4
	jb	.Lstore

	movl	$1, %eax

.Lstore:
	movq	%rax, (%rdx,%rcx,8)

	# Roll the sound speeds and advance to the next cell.
	movapd	%xmm2, %xmm1
	movapd	%xmm3, %xmm2
	addq	$56, %r8
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lloop

	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.note.GNU-stack,"",@progbits
