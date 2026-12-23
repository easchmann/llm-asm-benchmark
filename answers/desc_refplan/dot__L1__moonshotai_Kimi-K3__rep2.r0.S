	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y; result returned in xmm0

	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 4 partial sums, all 0.0
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & ~3 (vector loop bound)
	xorl	%ecx, %ecx		# i = 0

	# --- vector part: four doubles per iteration ---
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3] (unaligned)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 = x[i..] * y[i..]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate lane-wise
	addq	$4, %rcx
	jmp	.Lvec

	# --- horizontal reduction of ymm0 into xmm0 (low lane) ---
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = lanes 2,3
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = lanes (0+2, 1+3)
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = lane 1+3
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 low = total so far

	# --- scalar tail: remaining n mod 4 elements ---
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper			# clear upper YMM state, keep xmm0
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
