	.text
	.globl	axpy
	.type	axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   System V AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y
#   y[i] <- a * x[i] + y[i]
# Clobbers: rax, rcx, flags, ymm0-ymm2 (all caller-saved). No stack use.
axpy:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a, a, a, a}; low 64 bits still supply scalar a
	movq	%rdi, %rcx
	andq	$-4, %rcx			# rcx = n4 = n & ~3 (elements covered by vector loop)
	xorl	%eax, %eax			# i = 0

	cmpq	%rcx, %rax
	jge	.Ltail_entry			# n < 4: vector loop runs 0 times
.Lvec:
	vmovupd	(%rsi,%rax,8), %ymm1		# ymm1 = x[i..i+3]
	vmovupd	(%rdx,%rax,8), %ymm2		# ymm2 = y[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# ymm1 = a * x[i..i+3]
	vaddpd	%ymm1, %ymm2, %ymm2		# ymm2 = y[i..i+3] + a * x[i..i+3]
	vmovupd	%ymm2, (%rdx,%rax,8)		# store y[i..i+3]
	addq	$4, %rax
	cmpq	%rcx, %rax
	jl	.Lvec

.Ltail_entry:
	cmpq	%rdi, %rax
	jge	.Ldone				# n % 4 == 0: tail runs 0 times
.Ltail:
	vmovsd	(%rsi,%rax,8), %xmm1		# x[i]
	vmulsd	%xmm0, %xmm1, %xmm1		# a * x[i]
	vmovsd	(%rdx,%rax,8), %xmm2		# y[i]
	vaddsd	%xmm1, %xmm2, %xmm2		# y[i] + a * x[i]
	vmovsd	%xmm2, (%rdx,%rax,8)		# store y[i]
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Ltail

.Ldone:
	vzeroupper				# avoid AVX/SSE transition penalty for caller
	ret
	.size	axpy, .-axpy
