	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
# rcx = i, r8 = n4 = n & -4, rax = scalar running sum (tail)
# ymm0 = running total broadcast to 4 lanes, ymm3 = zero constant

prefix_sum:
	vpxor	%ymm0, %ymm0, %ymm0	# s = 0, broadcast in all lanes
	vpxor	%ymm3, %ymm3, %ymm3	# zero constant for blends
	movq	%rdi, %r8
	andq	$-4, %r8		# n4 = largest multiple of 4 <= n
	xorl	%ecx, %ecx		# i = 0
	cmpq	%r8, %rcx
	jae	.Ltail_init		# skip vector loop if n < 4

	.align	16
.Lvec_loop:
	# ymm1 = [x0, x1, x2, x3] = a[i..i+3]
	vmovdqu	(%rsi,%rcx,8), %ymm1

	# shift left by one 64-bit lane and add:
	# ymm2 = [x0, x0, x1, x2] -> [0, x0, x1, x2]
	vpermq	$0x90, %ymm1, %ymm2
	vpblendd $0x03, %ymm3, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1	# ymm1 = [x0, x0+x1, x1+x2, x2+x3]

	# shift left by two 64-bit lanes and add:
	# ymm2 = [.., .., x0, x0+x1] -> [0, 0, x0, x0+x1]
	vpermq	$0x40, %ymm1, %ymm2
	vpblendd $0x0f, %ymm3, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1	# in-block inclusive prefix

	# add broadcast previous total: final output values
	vpaddq	%ymm0, %ymm1, %ymm1
	vmovdqu	%ymm1, (%rdx,%rcx,8)	# out[i..i+3]

	# new running total = lane 3, broadcast to all lanes
	vpermq	$0xff, %ymm1, %ymm0

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvec_loop

.Ltail_init:
	vmovq	%xmm0, %rax		# scalar running sum (all lanes equal)
	cmpq	%rdi, %rcx
	jae	.Ldone			# n % 4 == 0 -> no tail

.Ltail_loop:
	addq	(%rsi,%rcx,8), %rax	# s += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = s
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum
