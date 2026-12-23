	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%eax, %eax		# running sum s = 0
	xorl	%ecx, %ecx		# i = 0

	# Vectorized part: process 4 elements at a time using AVX2.
	# For a block [x0,x1,x2,x3]:
	#   shift by one lane and add -> [x0, x0+x1, x1+x2, x2+x3]
	#   shift by two lanes and add -> [x0, x0+x1, x0+x1+x2, x0+..+x3]
	# Then add broadcast running sum.
	movq	%rdi, %r8
	andq	$-4, %r8		# r8 = n rounded down to multiple of 4
	testq	%r8, %r8
	je	.Ltail

	vpxor	%xmm3, %xmm3, %xmm3	# zero for shifting in

.Lvec:
	vmovdqu	(%rsi,%rcx,8), %ymm0	# [x0,x1,x2,x3]

	# ymm1 = [0, x0, x1, x2]  (shift whole 256-bit by 8 bytes up)
	vperm2i128	$0x08, %ymm0, %ymm3, %ymm1	# ymm1 = [0,0, x0,x1]
	vpalignr	$8, %ymm1, %ymm0, %ymm1		# per-lane: [0,x0, x1,x2]
	vpaddq	%ymm1, %ymm0, %ymm0	# [x0, x0+x1, x1+x2, x2+x3]

	# ymm1 = shift by 2 lanes (16 bytes)
	vperm2i128	$0x08, %ymm0, %ymm3, %ymm1	# low 128 = 0, high 128 = low of ymm0
	vpaddq	%ymm1, %ymm0, %ymm0	# full prefix within block

	vmovq	%rax, %xmm2
	vpbroadcastq	%xmm2, %ymm2
	vpaddq	%ymm2, %ymm0, %ymm0

	vmovdqu	%ymm0, (%rdx,%rcx,8)

	vextracti128	$1, %ymm0, %xmm1
	vpextrq	$1, %xmm1, %rax		# new running sum = last element

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvec

	vzeroupper

.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone
.Ltailloop:
	addq	(%rsi,%rcx,8), %rax
	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Ltailloop

.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
