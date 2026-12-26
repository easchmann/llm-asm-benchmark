# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i], i = 0..n-1
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx
# Uses AVX/AVX2 (256-bit, 4 doubles per iteration), no FMA.
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# rax = n rounded down to a multiple of 4 (end of the vector part)
	movq	%rdi, %rax
	andq	$-4, %rax
	# broadcast a to all four lanes of ymm0 (low lane still holds a)
	# (register-register broadcast of an xmm double requires AVX2)
	vbroadcastsd	%xmm0, %ymm0
	# rcx = element index i
	xorl	%ecx, %ecx

	# --- vector loop: 4 doubles at a time ---
.Lvec_loop:
	cmpq	%rax, %rcx
	jae	.Lvec_done
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec_loop
.Lvec_done:

	# --- scalar loop: remaining 0..3 doubles ---
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rcx,8)
	incq	%rcx
	jmp	.Lscalar_loop
.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy
