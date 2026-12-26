# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx; result in xmm0.
# AVX only (no AVX-512, no FMA), no calls, AT&T syntax, GNU assembler.

	.text
	.globl dot
	.type  dot, @function
dot:
	# rax = n & -4 : number of elements handled by the vector loop
	mov	rax, rdi
	and	rax, -4

	vxorpd	ymm0, ymm0, ymm0	# 4-lane accumulator

	xor	ecx, ecx		# i = 0
vector_loop:
	cmp	rcx, rax
	jae	2f
	vmovupd	ymm1, [rsi + rcx*8]		# x[i..i+3]
	vmulpd	ymm1, ymm1, [rdx + rcx*8]	# * y[i..i+3]
	vaddpd	ymm0, ymm0, ymm1
	add	rcx, 4
	jmp	vector_loop
2:
	# Horizontal reduction of ymm0 ([s0 s1 s2 s3])
	vextractf128 xmm1, ymm0, 1		# [s2 s3]
	vaddpd	xmm0, xmm0, xmm1		# [s0+s2 s1+s3]
	vunpckhpd xmm1, xmm1, xmm1		# broadcast high lane
	vaddsd	xmm0, xmm0, xmm1		# total

	# Scalar tail
	mov	rcx, rax
scalar_loop:
	cmp	rcx, rdi
	jae	3f
	vmovsd	xmm1, [rsi + rcx*8]
	vmulsd	xmm1, xmm1, [rdx + rcx*8]
	vaddsd	xmm0, xmm0, xmm1
	inc	rcx
	jmp	scalar_loop
3:
	vzeroupper
	ret
	.size	dot, .-dot
	.section .note.GNU-stack,"",@progbits
