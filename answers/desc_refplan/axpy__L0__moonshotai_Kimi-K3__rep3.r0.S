	.text
	.globl	axpy
	.type	axpy, @function
# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	vbroadcastsd %xmm0, %ymm0	# ymm0 = {a, a, a, a}
	xorl	%ecx, %ecx		# i = 0

# vector loop: four doubles per iteration, while i < rax
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)	# store y[i..i+3]
	addq	$4, %rcx
	jmp	.Lvec

# scalar loop: one double per iteration, while i < n
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# load x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# + y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)	# store y[i]
	addq	$1, %rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
