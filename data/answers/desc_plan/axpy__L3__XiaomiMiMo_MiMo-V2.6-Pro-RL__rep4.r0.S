	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# System V AMD64 ABI:  n = %rdi, a = %xmm0, x = %rsi, y = %rdx
	# y[i] = a * x[i] + y[i]  for i = 0 .. n-1
	# No callee-saved registers are used, so no prologue/epilogue stack work is needed.

	# Broadcast a into all four 64-bit lanes of %ymm0.
	# Lane 0 still holds a (for the scalar tail), lanes 0..1 hold (a,a) (for the 2-wide tail).
	vbroadcastsd	%xmm0, %ymm0

	# Derive loop/tail counts: %r8 = n >> 2  (4-wide iterations), %r9 = n & 3  (tail 0..3).
	movq	%rdi, %r8
	shrq	$2, %r8
	andl	$3, %edi		# %edi = n & 3, zero-extended into %rdi
	movq	%rdi, %r9

	testq	%r8, %r8
	je	.Ltail			# n < 4: skip the vector body entirely

	# ---- main loop: 4 doubles (32 bytes) per iteration ----
	.p2align 4
.Lloop:
	vmovupd	(%rsi), %ymm1		# load x[i .. i+3]   (unaligned-safe)
	vmovupd	(%rdx), %ymm2		# load y[i .. i+3]
	vmulpd	%ymm0, %ymm1, %ymm3	# ymm3 = a * x
	vaddpd	%ymm2, %ymm3, %ymm3	# ymm3 = a*x + y     (mul then add, no contraction)
	vmovupd	%ymm3, (%rdx)		# y[i .. i+3] = a*x[i..i+3] + y[i..i+3]
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%r8
	jne	.Lloop

.Ltail:
	# ---- tail: remaining (n & 3) elements ----
	testl	$2, %r9d
	je	.Lscalar		# 0 or 1 element left -> maybe just scalar

	# 2 doubles (16 bytes) step
	vmovupd	(%rsi), %xmm1
	vmovupd	(%rdx), %xmm2
	vmulpd	%xmm0, %xmm1, %xmm1	# xmm0 lanes 0..1 hold (a,a)
	vaddpd	%xmm2, %xmm1, %xmm1
	vmovupd	%xmm1, (%rdx)
	addq	$16, %rsi
	addq	$16, %rdx

.Lscalar:
	testl	$1, %r9d
	je	.Ldone

	# 1 double (8 bytes) step
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm0 lane 0 holds a
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
