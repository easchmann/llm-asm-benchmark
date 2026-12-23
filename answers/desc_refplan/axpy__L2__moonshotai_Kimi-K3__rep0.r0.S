	.text
	.globl	axpy
	.type	axpy, @function
# void axpy(long n, double a, const double *x, double *y)
#   n = rdi, a = xmm0, x = rsi, y = rdx
#   ecx = element index i, rax = n & -4 (end of vector part)
#   ymm0 = a broadcast to 4 lanes, ymm1 = temporary
axpy:
	vbroadcastsd	%xmm0, %ymm0		# all four lanes = a (low lane still a)
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to multiple of 4
	xorl	%ecx, %ecx			# i = 0

	# Vector loop: process 4 doubles per iteration.
.Lvec:
	cmpq	%rax, %rcx
	jae	.Ltail
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)		# store y[i..i+3]
	addq	$4, %rcx
	jmp	.Lvec

	# Scalar loop: handles the remaining n % 4 elements.
.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	%xmm0, %xmm1, %xmm1		# a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# + y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)		# store y[i]
	incq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
