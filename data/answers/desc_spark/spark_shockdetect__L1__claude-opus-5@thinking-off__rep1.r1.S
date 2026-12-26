	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Cell j (j = -1 .. n) base address: q + 56*(j+1)
# Per-cell doubles: 0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 eint
#
# Loop invariants (iteration for cell i):
#   rsi -> base of cell (i-1)  == q + 56*i
#       so cell i-1 at  +0, cell i at +56, cell i+1 at +112
#   rdx -> &shock[i]
#   rcx  = cells remaining
#   xmm0 = tiny, xmm8 = 0.5, xmm9 = 0.1, xmm10 = abs mask
#   xmm1 = c[i-1], xmm2 = c[i]   (rolling window; c[i+1] computed each pass)

spark_shockdetect:
	movq	%rdi, %rcx			# rcx = n (n >= 1)
	movsd	.Lhalf(%rip),    %xmm8
	movsd	.Ltenth(%rip),   %xmm9
	movsd	.Labsmask(%rip), %xmm10

	# c[-1] = sqrt(gamma*p/max(rho,tiny)) for cell -1 (at q+0) -> xmm1
	movsd	32(%rsi), %xmm1			# p[-1]
	mulsd	40(%rsi), %xmm1			# * gamma[-1]
	movsd	0(%rsi),  %xmm4			# rho[-1]
	maxsd	%xmm0,    %xmm4			# max(rho, tiny)
	divsd	%xmm4,    %xmm1
	sqrtsd	%xmm1,    %xmm1

	# c[0] for cell 0 (at q+56) -> xmm2
	movsd	88(%rsi), %xmm2			# p[0]
	mulsd	96(%rsi), %xmm2			# * gamma[0]
	movsd	56(%rsi), %xmm4			# rho[0]
	maxsd	%xmm0,    %xmm4
	divsd	%xmm4,    %xmm2
	sqrtsd	%xmm2,    %xmm2

	.p2align 4
.Lloop:
	# c[i+1] for cell i+1 (at rsi+112) -> xmm3
	movsd	144(%rsi), %xmm3		# p[i+1]
	mulsd	152(%rsi), %xmm3		# * gamma[i+1]
	movsd	112(%rsi), %xmm4		# rho[i+1]
	maxsd	%xmm0,     %xmm4
	divsd	%xmm4,     %xmm3
	sqrtsd	%xmm3,     %xmm3

	# pmin = min(p[i-1], p[i], p[i+1]) ; grad = |0.5*(p[i+1]-p[i-1])|
	movsd	32(%rsi),  %xmm5		# p[i-1]
	movsd	144(%rsi), %xmm6		# p[i+1]
	movapd	%xmm6,     %xmm7
	subsd	%xmm5,     %xmm7		# p[i+1] - p[i-1]
	minsd	88(%rsi),  %xmm5		# min(p[i-1], p[i])
	minsd	%xmm6,     %xmm5		# pmin
	mulsd	%xmm8,     %xmm7		# 0.5*(p[i+1]-p[i-1])
	andpd	%xmm10,    %xmm7		# grad
	mulsd	%xmm8,     %xmm5		# 0.5*pmin

	# cmin = min(c[i-1], c[i], c[i+1]) ; thr = -(0.1*cmin)
	movapd	%xmm1,  %xmm4
	minsd	%xmm2,  %xmm4
	minsd	%xmm3,  %xmm4			# cmin
	mulsd	%xmm9,  %xmm4			# 0.1*cmin
	xorpd	%xmm11, %xmm11
	subsd	%xmm4,  %xmm11			# -(0.1*cmin)

	# div = 0.5*(u[i+1] - u[i-1])      u is at cell offset +8
	movsd	120(%rsi), %xmm6		# u[i+1]
	subsd	8(%rsi),   %xmm6		# - u[i-1]
	mulsd	%xmm8,     %xmm6		# div

	# shock[i] = (grad >= 0.5*pmin) && (-(0.1*cmin) >= div)
	xorl	%eax, %eax
	comisd	%xmm5, %xmm7			# grad ? 0.5*pmin
	jb	.Lstore				# grad < 0.5*pmin (or unordered)
	comisd	%xmm6, %xmm11			# -(0.1*cmin) ? div
	jb	.Lstore
	movl	$1, %eax
.Lstore:
	movq	%rax, (%rdx)

	# slide the sound-speed window and advance pointers
	movapd	%xmm2, %xmm1			# c[i-1] <- c[i]
	movapd	%xmm3, %xmm2			# c[i]   <- c[i+1]
	addq	$56,  %rsi
	addq	$8,   %rdx
	decq	%rcx
	jne	.Lloop

	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.align	16
.Lhalf:
	.double	0.5
.Ltenth:
	.double	0.1
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0

	.section	.note.GNU-stack,"",@progbits
