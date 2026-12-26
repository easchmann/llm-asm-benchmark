	.text
	.globl	spmv
	.type	spmv, @function
	.p2align	4
spmv:
	pushq	%r12					# callee-saved scratch
	pushq	%r13
	movq	24(%rsp), %r12				# y argument (8 ret + 16 saved)
	leaq	(%r12,%rdi,8), %r13			# one past the end of y

	.p2align	4
.Lrow:
	movq	(%rdx), %r10				# k = rowptr[i]
	movq	8(%rdx), %rsi				# kend = rowptr[i+1]
	addq	$8, %rdx				# walk rowptr for the next row

	vpxor	%ymm0, %ymm0, %ymm0			# vector accumulators
	vpxor	%ymm1, %ymm1, %ymm1

	movq	%rsi, %r11				# n = kend - k
	subq	%r10, %r11
	cmpq	$8, %r11
	jb	.Lrest

	.p2align	4
.Lv8:
	vmovdqu	0(%rcx,%r10,8), %ymm2			# col[k..k+3]
	vmovdqu	32(%rcx,%r10,8), %ymm3			# col[k+4..k+7]
	vmovupd	0(%r8,%r10,8), %ymm4			# val[k..k+3]
	vmovupd	32(%r8,%r10,8), %ymm5			# val[k+4..k+7]
	vpcmpeqd %ymm6, %ymm6, %ymm6			# all-ones gather mask
	vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm7		# x[col[k..k+3]]
	vpcmpeqd %ymm6, %ymm6, %ymm6			# gather clobbers the mask
	vgatherqpd %ymm6, (%r9,%ymm3,8), %ymm8		# x[col[k+4..k+7]]
	vmulpd	%ymm4, %ymm7, %ymm7			# val * x
	vmulpd	%ymm5, %ymm8, %ymm8
	vaddpd	%ymm7, %ymm0, %ymm0
	vaddpd	%ymm8, %ymm1, %ymm1
	addq	$8, %r10
	subq	$8, %r11
	cmpq	$8, %r11
	jae	.Lv8

.Lrest:
	cmpq	$4, %r11
	jb	.Ltail
	vmovdqu	(%rcx,%r10,8), %ymm2			# one 4-wide chunk
	vmovupd	(%r8,%r10,8), %ymm4
	vpcmpeqd %ymm6, %ymm6, %ymm6
	vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm7
	vmulpd	%ymm4, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm0, %ymm0
	addq	$4, %r10

.Ltail:
	vpxor	%xmm6, %xmm6, %xmm6			# scalar tail accumulator
.Ltail_loop:
	cmpq	%rsi, %r10				# k == kend?
	jae	.Lreduce
	movq	(%rcx,%r10,8), %rax			# c = col[k]
	vmovsd	(%r8,%r10,8), %xmm2			# a = val[k]
	vmulsd	(%r9,%rax,8), %xmm2, %xmm2		# a * x[c]
	vaddsd	%xmm2, %xmm6, %xmm6
	addq	$1, %r10
	jmp	.Ltail_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm2		# fold accumulator lanes
	vaddpd	%xmm2, %xmm0, %xmm0
	vextractf128	$1, %ymm1, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0			# [u0, u1]
	vunpckhpd	%xmm0, %xmm0, %xmm2		# xmm2 = u1
	vaddsd	%xmm6, %xmm2, %xmm2			# u1 + tail
	vaddsd	%xmm2, %xmm0, %xmm0			# u0 + (u1 + tail)

	vmovsd	%xmm0, (%r12)				# y[i] = sum
	addq	$8, %r12
	cmpq	%r13, %r12
	jb	.Lrow

	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size	spmv, .-spmv
