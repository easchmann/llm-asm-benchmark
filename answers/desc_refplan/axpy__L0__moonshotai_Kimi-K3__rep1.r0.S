	.text
	.globl	axpy
	.type	axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   n = rdi, a = xmm0, x = rsi, y = rdx
#   rcx = i, rax = n & -4 (vector loop bound)
#   ymm0 = {a, a, a, a}, ymm1 = temporary
axpy:
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = a in all four lanes
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to multiple of 4
	xorl	%ecx, %ecx		# i = 0

	# Vector loop: process 4 doubles per iteration while i < (n & -4)
.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lscalar_check
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)	# store y[i..i+3]
	addq	$4, %rcx
	jmp	.Lvec_loop

	# Scalar loop: handle the remaining n % 4 elements
.Lscalar_check:
	cmpq	%rdi, %rcx
	jge	.Ldone
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1	# load x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# + y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)	# store y[i]
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
