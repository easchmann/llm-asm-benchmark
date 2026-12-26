# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i] for i in [0, n)

	.text
	.globl axpy
axpy:
	# System V: n = rdi, a = xmm0, x = rsi, y = rdx
	cmpq	$0, %rdi
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm0	# a broadcast to all lanes

	xorl	%r8d, %r8d		# i = 0

.Lloop4:
	leaq	4(%r8), %r9
	cmpq	%rdi, %r9
	ja	.Ltail_start

	# y[i:i+4] += a * x[i:i+4]  (unaligned vector access)
	vmovups	(%rsi,%r8,8), %ymm1
	vmulps	%ymm0, %ymm1, %ymm1
	vmovups	(%rdx,%r8,8), %ymm2
	vaddps	%ymm1, %ymm2, %ymm2
	vmovups	%ymm2, (%rdx,%r8,8)

	addq	$4, %r8
	jmp	.Lloop4

.Ltail_start:
.Ltail:
	# scalar remainder loop (handles any n mod 4 != 0)
	cmpq	%rdi, %r8
	jae	.Ldone

	vmovsd	(%rsi,%r8,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdx,%r8,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%r8,8)

	incq	%r8
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
