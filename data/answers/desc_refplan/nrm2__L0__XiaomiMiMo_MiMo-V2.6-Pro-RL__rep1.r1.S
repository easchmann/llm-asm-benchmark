	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x, result -> xmm0 (System V AMD64)

	vpxor	%xmm0, %xmm0, %xmm0		# zero the 4-lane accumulator (also clears upper bits)

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to a multiple of 4
	xorl	%ecx, %ecx			# i = 0

	# ---- vector part: 4 elements per iteration ----
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lvecdone
	vmovupd	(%rsi,%rcx,8), %ymm1		# unaligned load x[i..i+3]
	vmulpd	%ymm1, %ymm1, %ymm1		# squares
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvec

.Lvecdone:
	# ---- horizontal reduction of ymm0 into the low lane of xmm0 ----
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = upper 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0		# two lane sums
	vhaddpd	%xmm0, %xmm0, %xmm0		# low lane = sum of all 4 lanes

	# ---- scalar tail (also the whole loop when n < 4) ----
.Lscal:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscal

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
