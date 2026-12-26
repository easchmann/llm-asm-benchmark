	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n (>= 1), rsi = a, rdx = out
	vpxor	%ymm4, %ymm4, %ymm4	# zero constant used by blends
	vpxor	%ymm3, %ymm3, %ymm3	# carry: running total broadcast to all lanes
	xorl	%r8d, %r8d		# i = 0
	movq	%rdi, %r9
	andq	$-4, %r9		# r9 = n & -4: vector loop bound
	testq	%r9, %r9
	jz	.Ltail_init		# n < 4: skip vector loop entirely

	.p2align 4
.Lvec_loop:
	vmovdqu	(%rsi,%r8,8), %ymm0	# ymm0 = [a0,a1,a2,a3]

	# inclusive prefix sum within the 4-element block
	vpermq	$0x90, %ymm0, %ymm1	# [a0,a0,a1,a2]
	vpblendd $0x03, %ymm4, %ymm1, %ymm1	# [0,a0,a1,a2]
	vpaddq	%ymm1, %ymm0, %ymm0	# [a0, a0+a1, a1+a2, a2+a3]
	vpermq	$0x40, %ymm0, %ymm1	# [s0,s0,s0,s1]
	vpblendd $0x0F, %ymm4, %ymm1, %ymm1	# [0,0,s0,s1]
	vpaddq	%ymm1, %ymm0, %ymm0	# [p0,p1,p2,p3] = within-block prefix

	vpermq	$0xFF, %ymm0, %ymm2	# broadcast block total p3 to all lanes
	vpaddq	%ymm3, %ymm0, %ymm0	# add carry: global prefix values
	vmovdqu	%ymm0, (%rdx,%r8,8)	# store out[i..i+3]
	vpaddq	%ymm2, %ymm3, %ymm3	# carry += block total (only loop-carried dep)

	addq	$4, %r8
	cmpq	%r9, %r8
	jb	.Lvec_loop

.Ltail_init:
	vmovq	%xmm3, %rax		# running total (0 if vector loop never ran)

	# scalar tail: process remaining n mod 4 elements (0..3 iterations)
	cmpq	%rdi, %r8
	jae	.Ldone
	.p2align 4
.Ltail_loop:
	movq	(%rsi,%r8,8), %rcx
	addq	%rcx, %rax
	movq	%rax, (%rdx,%r8,8)
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
