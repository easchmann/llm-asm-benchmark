# double spark_cfldt(long n, const double *q, double dx, double cfl)
# System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
# Cell layout: 7 doubles: [rho, u, v, w, p, gamma, e]
#   offsets:    0    8   16  24  32   40     48   (bytes)

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function

spark_cfldt:
	# xmm2 = 1.0 / dx
	mov	$0x3FF0000000000000, %rax	# 1.0
	movq	%rax, %xmm2
	divsd	%xmm0, %xmm2

	# xmm5 = sign-bit clearing mask for fabs
	mov	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm5

	xorpd	%xmm3, %xmm3		# xmm3 = running maximum rate = 0.0
	mov	%rsi, %r8		# r8 = pointer to current cell
	xor	%rcx, %rcx		# rcx = cell index

.Lloop:
	cmp	%rdi, %rcx
	jge	.Ldone

	movsd	8(%r8), %xmm4		# u
	andpd	%xmm5, %xmm4		# |u|

	movsd	40(%r8), %xmm6		# gamma
	mulsd	32(%r8), %xmm6		# gamma * p
	divsd	(%r8), %xmm6		# gamma * p / rho
	sqrtsd	%xmm6, %xmm6		# c = sqrt(gamma * p / rho)

	addsd	%xmm6, %xmm4		# |u| + c
	mulsd	%xmm2, %xmm4		# rate = (|u| + c) * (1/dx)
	maxsd	%xmm4, %xmm3		# running max

	add	$56, %r8		# next cell (7 * 8 bytes)
	inc	%rcx
	jmp	.Lloop

.Ldone:
	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm3		# compare max with 0.0
	jne	.Lnonzero

	# max rate == 0: return DBL_MAX
	mov	$0x7FEFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm0
	ret

.Lnonzero:
	movapd	%xmm1, %xmm0		# cfl
	divsd	%xmm3, %xmm0		# cfl / max_rate
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
