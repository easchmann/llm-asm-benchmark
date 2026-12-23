	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = accumulator of squares
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3
	xorl	%ecx, %ecx			# i = 0

	# ---- vector part: 4 doubles per iteration ----
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1		# ymm1 = x[i..i+3] (unaligned)
	vmulpd	%ymm1, %ymm1, %ymm1		# squares
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate
	addq	$4, %rcx
	jmp	.Lvec

	# ---- horizontal reduction of the 4 lanes into lane 0 ----
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1		# xmm1 = upper 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = (a0+a2, a1+a3)
	vhaddpd	%xmm0, %xmm0, %xmm0		# xmm0[0] = sum of all 4 lanes

	# ---- scalar tail: i = rcx .. n-1 ----
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	jmp	.Lscalar

	# ---- sqrt and return ----
.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0		# xmm0 = sqrt(sum of squares)
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
