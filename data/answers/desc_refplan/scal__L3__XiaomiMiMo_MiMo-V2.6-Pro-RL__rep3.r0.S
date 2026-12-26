	.file	"scal.S"

	.text
	.globl	scal
	.type	scal, @function
scal:
	# System V: rdi = n, rsi = x, xmm0 = a
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = a replicated in 4 lanes
						# (xmm0 lane 0 still holds a)

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3  (end of vector part)
	xorq	%rcx, %rcx			# i = 0

	testq	%rax, %rax
	jz	.Lscalar			# n = 1,2,3 -> no vector work

	.align	16
.Lvector:
	vmulpd	(%rsi,%rcx,8), %ymm0, %ymm1	# ymm1 = x[i..i+3] * a
	vmovupd	%ymm1, (%rsi,%rcx,8)		# store back in place
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone				# n multiple of 4 -> no tail

.Lscalar_loop:
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1	# xmm1 = x[i] * a
	vmovsd	%xmm1, (%rsi,%rcx,8)		# store back in place
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
