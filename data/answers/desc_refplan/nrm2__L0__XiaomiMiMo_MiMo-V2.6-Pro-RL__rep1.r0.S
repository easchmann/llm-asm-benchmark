	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x, result -> xmm0

	vpxor	xmm0, xmm0, xmm0		# 4 lane accumulator ymm0 = 0.0

	mov	rax, rdi
	and	rax, -4				# rax = n rounded down to multiple of 4
	xor	ecx, ecx			# i = 0

	# ---- vector part: 4 elements per iteration ----
.Lvec:
	cmp	rcx, rax
	jge	.Lvecdone
	vmovupd	ymm1, [rsi + rcx*8]		# unaligned load x[i..i+3]
	vmulpd	ymm1, ymm1, ymm1		# squares
	vaddpd	ymm0, ymm0, ymm1
	add	rcx, 4
	jmp	.Lvec

.Lvecdone:
	# ---- horizontal reduction of ymm0 into low lane of xmm0 ----
	vextractf128	xmm1, ymm0, 1		# xmm1 = upper 128 bits
	vaddpd	xmm0, xmm0, xmm1		# two lane sums
	vhaddpd	xmm0, xmm0, xmm0		# low lane = sum of all 4 lanes

	# ---- scalar tail / whole loop for n < 4 ----
.Lscal:
	cmp	rcx, rdi
	jge	.Ldone
	vmovsd	xmm1, [rsi + rcx*8]
	vmulsd	xmm1, xmm1, xmm1
	vaddsd	xmm0, xmm0, xmm1
	inc	rcx
	jmp	.Lscal

.Ldone:
	vsqrtsd	xmm0, xmm0, xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
