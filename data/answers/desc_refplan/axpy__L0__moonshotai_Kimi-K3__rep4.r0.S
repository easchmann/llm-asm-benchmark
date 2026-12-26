# void axpy(long n, double a, const double *x, double *y)
# System V AMD64: n = rdi, a = xmm0, x = rsi, y = rdx
# y[i] = a * x[i] + y[i]

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	movq	%rdi, %rax		# rax = n
	andq	$-4, %rax		# rax = n rounded down to multiple of 4
	xorl	%ecx, %ecx		# i = 0
	vbroadcastsd %xmm0, %ymm0	# ymm0 = [a, a, a, a]; xmm0 low lane = a

	# vector loop: 4 doubles per iteration, i in [0, n & -4)
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3] (unaligned)
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)	# y[i..i+3] = result
	addq	$4, %rcx
	jmp	.Lvec

	# scalar loop: remaining n mod 4 elements (all of them if n < 4)
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)	# y[i] = result
	addq	$1, %rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
