	.file	"ni_flattening.S"
	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
# void ni_flattening(long n /*rdi*/, const double *q /*rsi*/, double *flat /*rdx*/)
# Cell i (i = 0..n-1) fields live at q[7*(i+2)+v]:
#   vx[i]   = q[7i+15]  (byte 120 + 56i)
#   P[i]    = q[7i+18]  (byte 144 + 56i)
#   gamma[i]= q[7i+19]  (byte 152 + 56i)
#   P[i-1]  = q[7i+11]  (byte  88 + 56i)
#   P[i+1]  = q[7i+25]  (byte 200 + 56i)
#   P[i-2]  = q[7i+4]   (byte  32 + 56i)
#   P[i+2]  = q[7i+32]  (byte 256 + 56i)
#   vx[i+1] = q[7i+22]  (byte 176 + 56i)
ni_flattening:
	testq	%rdi, %rdi
	jle	.Lret
.Lloop:
	# d = |P[i+1] - P[i-1]|
	movsd	200(%rsi), %xmm0
	subsd	88(%rsi), %xmm0
	andpd	.Labs(%rip), %xmm0		# xmm0 = d

	# denom = max(|P[i+2] - P[i-2]|, 1e-99)
	movsd	256(%rsi), %xmm1
	subsd	32(%rsi), %xmm1
	andpd	.Labs(%rip), %xmm1
	maxsd	.Lc_eps(%rip), %xmm1		# xmm1 = denom

	# b = d / denom
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			# xmm2 = b

	# z = d / (gamma[i] * P[i])
	movsd	144(%rsi), %xmm3
	mulsd	152(%rsi), %xmm3		# gamma[i]*P[i]
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4			# xmm4 = z

	# t1 = clamp((0.85 - b)/0.10, 0, 1) = clamp(8.5 - 10*b, 0, 1)
	mulsd	.Lc10(%rip), %xmm2		# 10*b
	movsd	.Lc8p5(%rip), %xmm5
	subsd	%xmm2, %xmm5			# 8.5 - 10*b
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm5			# >= 0
	minsd	.Lc1(%rip), %xmm5		# <= 1, xmm5 = t1

	# t2 = min((0.75 - z)/0.50, 1) = min(1.5 - 2*z, 1)
	addsd	%xmm4, %xmm4			# 2*z
	movsd	.Lc1p5(%rip), %xmm6
	subsd	%xmm4, %xmm6			# 1.5 - 2*z
	minsd	.Lc1(%rip), %xmm6		# xmm6 = t2

	# r = min(max(t1, t2), 1)
	maxsd	%xmm6, %xmm5
	minsd	.Lc1(%rip), %xmm5		# xmm5 = r

	# if (vx[i+1] < vx[i]) flat[i] = r; else flat[i] = 1
	movsd	176(%rsi), %xmm0		# vx[i+1]
	ucomisd	120(%rsi), %xmm0		# vx[i+1] vs vx[i]
	jb	.Lstore
	movsd	.Lc1(%rip), %xmm5
.Lstore:
	movsd	%xmm5, (%rdx)
	addq	$56, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Lloop
.Lret:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata.cst16,"aM",@progbits,16
	.p2align	4
.Labs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.rodata.cst8,"aM",@progbits,8
	.p2align	3
.Lc_eps:
	.double	1e-99
.Lc10:
	.double	10.0
.Lc8p5:
	.double	8.5
.Lc1p5:
	.double	1.5
.Lc1:
	.double	1.0

	.section	.note.GNU-stack,"",@progbits
