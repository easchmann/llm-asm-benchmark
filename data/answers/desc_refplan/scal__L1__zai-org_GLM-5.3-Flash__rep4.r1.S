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
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a,a,a,a}; low lane still a

	mov		%rdi, %rax
	and		$-4, %rax		# rax = n & -4 : end of the vector part
	xor		%rcx, %rcx		# rcx = i = 0

	# ---- vector loop: x[i..i+3] *= a, while i < rax ----
.Lvec:
	cmp		%rax, %rcx
	jae		.Ltail
	vmovupd		(%rsi,%rcx,8), %ymm1
	vmulpd		%ymm0, %ymm1, %ymm1
	vmovupd		%ymm1, (%rsi,%rcx,8)
	add		$4, %rcx
	jmp		.Lvec

	# ---- scalar loop: remaining elements (1-3, or 0-3 when n < 4) ----
.Ltail:
	cmp		%rdi, %rcx
	jae		.Ldone
	vmulsd		(%rsi,%rcx,8), %xmm0, %xmm1
	vmovsd		%xmm1, (%rsi,%rcx,8)
	inc		%rcx
	jmp		.Ltail

.Ldone:
	vzeroupper
	ret
	.size scal, .-scal
