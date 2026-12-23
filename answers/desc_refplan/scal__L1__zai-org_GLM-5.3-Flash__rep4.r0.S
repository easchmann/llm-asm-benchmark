# void scal(long n, double a, double *x)
# x[i] <- a * x[i] for i in [0, n)
#
# System V: n in rdi, a in xmm0, x in rsi.
# Vector part: AVX, 4 doubles per iteration on the first (n & -4) elements.
# Scalar part: handles the remaining 1-3 (or all, if n < 4) elements.

	.text
	.globl scal
	.type scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	vbroadcastsd	ymm0, xmm0		# ymm0 = {a,a,a,a}; low lane still a

	mov		rax, rdi
	and		rax, -4			# rax = n & -4 : end of the vector part
	xor		rcx, rcx		# rcx = i = 0

	# ---- vector loop: x[i..i+3] *= a, while i < rax ----
	.Lvec:
		cmp		rcx, rax
		jae		.Ltail
		vmovupd	ymm1, [rsi + 8*rcx]
		vmulpd	ymm1, ymm1, ymm0
		vmovupd	[rsi + 8*rcx], ymm1
		add		rcx, 4
		jmp		.Lvec

	# ---- scalar loop: remaining elements (1-3, or 0-3 when n < 4) ----
	.Ltail:
		cmp		rcx, rdi
		jae		.Ldone
		vmulsd	xmm1, xmm0, [rsi + 8*rcx]
		vmovsd	[rsi + 8*rcx], xmm1
		inc		rcx
		jmp		.Ltail

	.Ldone:
		vzeroupper
		ret
	.size scal, .-scal
