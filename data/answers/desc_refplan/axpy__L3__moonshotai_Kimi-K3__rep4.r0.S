	.file	"axpy.S"
	.text
	.globl	axpy
	.type	axpy, @function
# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = {a, a, a, a}; low lane xmm0 still = a
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4: end of the vector part
	xorl	%ecx, %ecx		# rcx = i = 0

	# Vector part: process 4 doubles per iteration while i < (n & -4)
.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lscalar_loop
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)	# y[i..i+3] = y[i..i+3] + a*x[i..i+3]
	addq	$4, %rcx
	jmp	.Lvec_loop

	# Scalar part: handle the remaining n & 3 elements while i < n
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)	# y[i] = y[i] + a*x[i]
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
