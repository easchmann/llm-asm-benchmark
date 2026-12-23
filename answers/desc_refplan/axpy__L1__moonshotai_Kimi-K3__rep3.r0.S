	.text
	.globl	axpy
	.type	axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
#   rcx = i, rax = n & -4 (vector loop bound)
#   ymm0 = a broadcast to 4 lanes, ymm1 = temporary
axpy:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	vbroadcastsd %xmm0, %ymm0	# ymm0 = (a, a, a, a); xmm0 still holds a
	xorl	%ecx, %ecx		# i = 0

	cmpq	%rax, %rcx
	jge	.Lscalar		# skip vector loop if n < 4

.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)	# y[i..i+3] = a*x[i..i+3] + y[i..i+3]
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvector

.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone			# finish when i == n (handles n % 4 tail)
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)	# y[i] = a*x[i] + y[i]
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
