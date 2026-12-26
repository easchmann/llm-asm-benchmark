	.file	"nrm2.S"
	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x, result in xmm0
	vxorpd	%ymm0, %ymm0, %ymm0		# vector accumulator = 0
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3 (vectorized length)
	xorl	%ecx, %ecx			# i = 0

.Lvector:
	cmpq	%rax, %rcx
	jge	.Lreduce			# tail / all done -> reduce
	vmovupd	(%rsi,%rcx,8), %ymm1		# load 4 doubles (unaligned)
	vmulpd	%ymm1, %ymm1, %ymm1		# squares
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate
	addq	$4, %rcx
	jmp	.Lvector

.Lreduce:
	# horizontal reduction of the 4 lanes of ymm0 into lane 0 of xmm0
	vextractf128	$1, %ymm0, %xmm1	# upper 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1	# lane 1 -> lane 0
	vaddpd	%xmm1, %xmm0, %xmm0		# lane 0 = sum of all 4

.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1		# tail elements
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0		# sqrt(sum of squares)
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
