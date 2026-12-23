# void axpy(long n, double a, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n, xmm0 = a, rsi = x, rdx = y
#
# Only caller-saved registers are used; no stack frame is needed.
# rax = n & -4 (end of vector part), rcx = index i,
# ymm0 = {a,a,a,a}, ymm1/xmm1 = temporary.

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a, a, a, a} (xmm0 stays = a)
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to multiple of 4
	xorl	%ecx, %ecx			# i = 0

	# ---- vector loop: process 4 doubles per iteration ----
.Lvec_test:
	cmpq	%rax, %rcx
	jge	.Lscal_test			# while (i < n & -4)
	vmovupd	(%rsi,%rcx,8), %ymm1		# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)		# y[i..i+3] = ymm1
	addq	$4, %rcx
	jmp	.Lvec_test

	# ---- scalar loop: remaining n % 4 elements ----
.Lscal_test:
	cmpq	%rdi, %rcx
	jge	.Ldone				# while (i < n)
	vmovsd	(%rsi,%rcx,8), %xmm1		# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1		# xmm1 = a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)		# y[i] = xmm1
	addq	$1, %rcx
	jmp	.Lscal_test

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
