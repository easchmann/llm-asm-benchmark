# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i], for i in [0, n)
# GNU assembler, AT&T syntax, System V x86-64 Linux.

	.text
	.globl axpy
axpy:
	# Broadcast the scalar a to all 4 lanes of ymm0.
	# The low lane of ymm0 still holds a, so it doubles as the
	# scalar operand for the tail loop.
	vbroadcastsd	%xmm0, %ymm0

	# rax = n rounded down to a multiple of 4  (end of vector part)
	movq	%rdi, %rax
	andq	$-4, %rax

	# rcx = element index i
	xorl	%ecx, %ecx
	jmp	.Lvec_check

	# ---- Vector part: 4 doubles per iteration ----
.Lvec_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1        # ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1         # ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)        # y[i..i+3] = result
	addq	$4, %rcx

.Lvec_check:
	cmpq	%rax, %rcx
	jb	.Lvec_loop

	# ---- Scalar part: remaining n mod 4 elements ----
	cmpq	%rdi, %rcx
	jae	.Ldone
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1        # xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1         # xmm1 = a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)        # y[i] = result
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy
	.type	axpy, @function
