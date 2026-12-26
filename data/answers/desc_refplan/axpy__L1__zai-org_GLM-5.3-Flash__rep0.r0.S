# void axpy(long n, double a, const double *x, double *y)
# Computes y[i] = a * x[i] + y[i] for i in [0, n).
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses AVX (256-bit) for the main loop, scalar VEX forms for the tail.

	.text
	.globl axpy
	.type  axpy, @function
axpy:
	# Inputs: rdi = n, xmm0 = a, rsi = x, rdx = y
	# rax = n rounded down to a multiple of 4 = n & -4
	movq	%rdi, %rax
	andq	$-4, %rax

	# Broadcast the scalar a to all four lanes of ymm0.
	# (Low lane of ymm0 still contains a, usable for the scalar tail.)
	vbroadcastsd	%xmm0, %ymm0

	# rcx = element index i
	xorl	%ecx, %ecx

	# ---- Vector loop: 4 doubles per iteration ----
	# while (i < n4)  { y[i..i+3] = a * x[i..i+3] + y[i..i+3]; i += 4; }
.Lvector:
	cmpq	%rax, %rcx
	jae	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvector

	# ---- Scalar loop: remaining n % 4 elements ----
	# while (i < n)  { y[i] = a * x[i] + y[i]; i += 1; }
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rcx,8)
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy
