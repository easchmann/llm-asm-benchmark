# axpy(long n, double a, const double *x, double *y)
#
# Computes y[i] += a * x[i] for i = 0 .. n-1.
#
# System V AMD64 ABI:  %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
#
# Structure:
#   stage A: 16 elements / iteration  (counter %rcx = n >> 4)
#   stage B:  4 elements / iteration  (counter %rax = (n >> 2) & 3)
#   stage C:  1 element  / iteration  (counter %r8  = n & 3)
#
# 16*(n>>4) + 4*((n>>2)&3) + (n&3) == n, so every element is handled
# exactly once and no load/store ever runs past index n-1.
# All loads/stores are unaligned (vmovupd / memory operand of vaddpd).
# No FMA, no AVX-512, no calls, no stack usage, no callee-saved registers.

	.text
	.globl	axpy
	.type	axpy,@function
axpy:
	# Broadcast a into 4 lanes of ymm1; xmm0 is kept for the scalar tail.
	vbroadcastsd	%xmm0, %ymm1

	# Set up the three trip counters.
	movq	%rdi, %rcx
	shrq	$4, %rcx		# %rcx = n >> 4            (16-element blocks)
	movq	%rdi, %rax
	shrq	$2, %rax
	andq	$3, %rax		# %rax = (n >> 2) & 3      (4-element blocks)
	movq	%rdi, %r8
	andq	$3, %r8			# %r8  = n & 3             (scalar remainder)

	# ---------------- stage A : 16 doubles per iteration ----------------
	testq	%rcx, %rcx
	jz	.Lb_guard

	.p2align 4
.La:
	vmovupd	0(%rsi), %ymm2
	vmovupd	32(%rsi), %ymm3
	vmovupd	64(%rsi), %ymm4
	vmovupd	96(%rsi), %ymm5

	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5

	vaddpd	0(%rdx), %ymm2, %ymm2
	vaddpd	32(%rdx), %ymm3, %ymm3
	vaddpd	64(%rdx), %ymm4, %ymm4
	vaddpd	96(%rdx), %ymm5, %ymm5

	vmovupd	%ymm2, 0(%rdx)
	vmovupd	%ymm3, 32(%rdx)
	vmovupd	%ymm4, 64(%rdx)
	vmovupd	%ymm5, 96(%rdx)

	addq	$128, %rsi
	addq	$128, %rdx
	decq	%rcx
	jnz	.La

	# ---------------- stage B : 4 doubles per iteration -----------------
.Lb_guard:
	testq	%rax, %rax
	jz	.Lc_guard

	.p2align 4
.Lb:
	vmovupd	0(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	0(%rdx), %ymm2, %ymm3
	vmovupd	%ymm3, 0(%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rax
	jnz	.Lb

	# ---------------- stage C : 1 double per iteration ------------------
.Lc_guard:
	testq	%r8, %r8
	jz	.Ldone

	.p2align 4
.Lc:
	vmovsd	0(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	0(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, 0(%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jnz	.Lc

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
