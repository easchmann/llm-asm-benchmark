# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi

	.text
	.globl scal
scal:
	# rax = n & -4  (number of elements handled by the vector loop)
	lea	rax, [3*rdi]        # unused scratch to avoid touching flags; see below
	mov	rax, rdi
	and	rax, -4
	# rcx = 0 (element index)
	xor	ecx, ecx
	# test: if rax == 0, skip vector loop entirely
	test	rax, rax
	je	.Lscalar

	# ymm0 = {a, a, a, a}
	vbroadcastsd	ymm0, xmm0
.Lvec:
	vmovupd	ymm1, [rsi + 8*rcx]
	vmulpd	ymm1, ymm1, ymm0
	vmovupd	[rsi + 8*rcx], ymm1
	add	rcx, 4
	cmp	rcx, rax
	jb	.Lvec

.Lscalar:
	# tail: elements rcx .. n-1, one at a time
	cmp	rcx, rdi
	jae	.Ldone
.Ltail:
	vmulsd	xmm1, xmm0, [rsi + 8*rcx]
	vmovsd	[rsi + 8*rcx], xmm1
	inc	rcx
	cmp	rcx, rdi
	jb	.Ltail

.Ldone:
	vzeroupper
	ret
	.type	scal, @function
	.size	scal, .-scal
