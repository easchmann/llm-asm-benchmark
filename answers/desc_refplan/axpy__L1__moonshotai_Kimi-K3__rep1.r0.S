	.text
	.globl	axpy
	.type	axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   n in rdi, a in xmm0, x in rsi, y in rdx
#   rcx = element index i
#   rax = n rounded down to a multiple of 4 (end of vector part)
#   ymm0 = a broadcast to 4 lanes, ymm1 = temporary
axpy:
	# Broadcast a into all four lanes of ymm0.
	# The low lane of ymm0/xmm0 still holds a for the scalar part.
	vbroadcastsd	%xmm0, %ymm0

	# rax = n & -4
	movq	%rdi, %rax
	andq	$-4, %rax

	# i = 0
	xorl	%ecx, %ecx

	# ---- vector loop: 4 doubles per iteration (AVX, unaligned) ----
	testq	%rax, %rax
	je	.Lscalar		# rax == 0 (n < 4): nothing to vectorize
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)	# y[i..i+3] = result
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

	# ---- scalar loop: elements n & ~3 .. n-1 (VEX scalar forms) ----
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
.Lsc:
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)	# y[i] = result
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lsc

.Ldone:
	vzeroupper			# avoid AVX/SSE transition penalties
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
