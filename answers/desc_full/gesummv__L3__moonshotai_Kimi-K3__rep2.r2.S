	.text
	.globl	gesummv
	.type	gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
#   rdi = n,      xmm0 = alpha, xmm1 = beta
#   rsi = A,      rdx = B,      rcx = tmp
#   r8  = x,      r9  = y
#
# y[i] = alpha * (A[i][:] . x) + beta * (B[i][:] . x)
gesummv:
	pushq	%r12
	pushq	%r13

	xorl	%r10d, %r10d		# i = 0
.Lrow:
	cmpq	%rdi, %r10
	jge	.Ldone

	movq	%r10, %rax
	imulq	%rdi, %rax		# rax = i * n
	leaq	(%rsi,%rax,8), %r12	# r12 = &A[i][0]
	leaq	(%rdx,%rax,8), %r13	# r13 = &B[i][0]

	vxorpd	%ymm2, %ymm2, %ymm2	# A dot x vector accumulators
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4	# B dot x vector accumulators
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%xmm10, %xmm10, %xmm10	# A scalar tail accumulator
	vxorpd	%xmm11, %xmm11, %xmm11	# B scalar tail accumulator
	xorl	%r11d, %r11d		# j = 0

.Lvec8:					# 8 doubles per iteration
	leaq	8(%r11), %rax
	cmpq	%rdi, %rax
	ja	.Lvec4
	vmovupd	(%r8,%r11,8), %ymm8	# x[j+0..j+3]
	vmovupd	32(%r8,%r11,8), %ymm9	# x[j+4..j+7]
	vmovupd	(%r12,%r11,8), %ymm6
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	32(%r12,%r11,8), %ymm7
	vmulpd	%ymm9, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	vmovupd	(%r13,%r11,8), %ymm6
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	32(%r13,%r11,8), %ymm7
	vmulpd	%ymm9, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$8, %r11
	jmp	.Lvec8

.Lvec4:					# one optional 4-double block
	leaq	4(%r11), %rax
	cmpq	%rdi, %rax
	ja	.Lscalar
	vmovupd	(%r8,%r11,8), %ymm8
	vmovupd	(%r12,%r11,8), %ymm6
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	(%r13,%r11,8), %ymm7
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm4, %ymm4
	addq	$4, %r11

.Lscalar:				# remaining 0..3 doubles;
					# use separate accumulators because
					# vaddsd zeroes destination bits 255:128
	cmpq	%rdi, %r11
	jge	.Lhsum
	vmovsd	(%r12,%r11,8), %xmm6
	vmulsd	(%r8,%r11,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm10, %xmm10
	vmovsd	(%r13,%r11,8), %xmm7
	vmulsd	(%r8,%r11,8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm11, %xmm11
	addq	$1, %r11
	jmp	.Lscalar

.Lhsum:
	vaddpd	%ymm3, %ymm2, %ymm2	# combine A partial sums
	vaddpd	%ymm5, %ymm4, %ymm4	# combine B partial sums

	# horizontal sum of ymm2 -> low lane of xmm2  (A[i][:] . x)
	vextractf128	$1, %ymm2, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm10, %xmm2, %xmm2	# add scalar tail sum for A

	# horizontal sum of ymm4 -> low lane of xmm4  (B[i][:] . x)
	vextractf128	$1, %ymm4, %xmm7
	vaddpd	%xmm7, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm7
	vaddsd	%xmm7, %xmm4, %xmm4
	vaddsd	%xmm11, %xmm4, %xmm4	# add scalar tail sum for B

	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * (A[i][:] . x)
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = intermediate (scratch, unchecked)
	vmulsd	%xmm1, %xmm4, %xmm4	# beta * (B[i][:] . x)
	vaddsd	%xmm4, %xmm2, %xmm2	# sum of the two
	vmovsd	%xmm2, (%r9,%r10,8)	# y[i]

	addq	$1, %r10
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
