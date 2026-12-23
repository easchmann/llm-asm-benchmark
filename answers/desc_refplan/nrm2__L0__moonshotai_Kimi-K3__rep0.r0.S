	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = s = {0,0,0,0}
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4 (vector loop bound)
	xorl	%ecx, %ecx			# rcx = i = 0
.Lvloop:
	cmpq	%rax, %rcx
	jge	.Lvdone
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd	%ymm1, %ymm1, %ymm1		# square each lane
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate squares
	addq	$4, %rcx
	jmp	.Lvloop
.Lvdone:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high two lanes
	vaddpd	%xmm1, %xmm0, %xmm0		# fold: {s0+s2, s1+s3}
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = s1+s3
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 low = total of 4 lanes
.Lsloop:
	cmpq	%rdi, %rcx
	jge	.Lsdone
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	%xmm1, %xmm1, %xmm1		# square it
	vaddsd	%xmm1, %xmm0, %xmm0		# accumulate
	incq	%rcx
	jmp	.Lsloop
.Lsdone:
	vsqrtsd	%xmm0, %xmm0, %xmm0		# return sqrt(s)
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
