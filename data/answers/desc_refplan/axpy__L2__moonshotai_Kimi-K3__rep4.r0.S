	.text
	.globl	axpy
	.type	axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = { a, a, a, a }

	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4

	xorl	%ecx, %ecx		# i = 0

	# Vector part: process 4 doubles per iteration
.Lvecloop:
	cmpq	%rax, %rcx
	jge	.Lscalarloop
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)	# y[i..i+3] = ymm1
	addq	$4, %rcx
	jmp	.Lvecloop

	# Scalar part: remaining n & 3 elements
.Lscalarloop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)	# y[i] = xmm1
	addq	$1, %rcx
	jmp	.Lscalarloop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
