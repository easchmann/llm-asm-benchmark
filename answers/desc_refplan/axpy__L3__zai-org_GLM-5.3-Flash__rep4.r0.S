# void axpy(long n, double a, const double *x, double *y)
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx.
# Computes y[i] += a * x[i] for i in [0, n).

	.text
	.globl axpy
	.type  axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a,a,a,a} (low lane still a)

	movq		%rdi, %rax		# rax = n
	andq		$-4, %rax		# rax = n & ~3  (vector-part end index)
	xorl		%ecx, %ecx		# rcx = i = 0

	cmpq		%rax, %rcx
	jae		.Lscalar		# skip vector loop if i >= n4

.Lvec_loop:
	vmovupd		(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3]
	vmulpd		%ymm0, %ymm1, %ymm1	# ymm1 *= a
	vaddpd		(%rdx,%rcx,8), %ymm1, %ymm1
	vmovupd		%ymm1, (%rdx,%rcx,8)	# y[i..i+3] = ymm1
	addq		$4, %rcx
	cmpq		%rax, %rcx
	jb		.Lvec_loop

.Lscalar:
	cmpq		%rdi, %rcx
	jae		.Ldone			# skip tail if i >= n

.Lscalar_loop:
	vmovsd		(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd		%xmm0, %xmm1, %xmm1	# xmm1 *= a
	vaddsd		(%rdx,%rcx,8), %xmm1, %xmm1
	vmovsd		%xmm1, (%rdx,%rcx,8)	# y[i] = xmm1
	incq		%rcx
	cmpq		%rdi, %rcx
	jb		.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size  axpy, .-axpy
