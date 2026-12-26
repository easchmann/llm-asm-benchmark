	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns s = sum_{i=0}^{n-1} x[i]*y[i] in xmm0
dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# acc0 = 0
	vxorpd	%ymm1, %ymm1, %ymm1	# acc1 = 0

	movq	%rdi, %rax
	andq	$-8, %rax		# rax = n rounded down to multiple of 8
	je	.Lblock4		# fewer than 8 elements: skip main loop

	xorl	%ecx, %ecx		# i = 0
.Lloop8:
	vmovupd	(%rsi,%rcx,8), %ymm4	# x[i..i+3]
	vmovupd	(%rdx,%rcx,8), %ymm5	# y[i..i+3]
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0	# acc0 += x*y

	vmovupd	32(%rsi,%rcx,8), %ymm6	# x[i+4..i+7]
	vmovupd	32(%rdx,%rcx,8), %ymm7	# y[i+4..i+7]
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1	# acc1 += x*y

	addq	$8, %rcx
	cmpq	%rax, %rcx
	jb	.Lloop8

.Lblock4:
	vaddpd	%ymm1, %ymm0, %ymm0	# merge the two accumulators

	testq	$4, %rdi		# at least 4 elements left?
	je	.Lreduce
	vmovupd	(%rsi,%rax,8), %ymm4
	vmovupd	(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax

.Lreduce:
	# horizontal sum of ymm0 into xmm0 (low 64 bits)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = (a0+a2, a1+a3)
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# s = a0+a2 + a1+a3

	# scalar tail (0..3 remaining elements)
	cmpq	%rdi, %rax
	jae	.Ldone
.Ltail:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	(%rdx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
