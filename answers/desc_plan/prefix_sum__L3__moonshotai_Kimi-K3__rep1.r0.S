# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#
# Blocked scan: AVX2 computes 4 local prefixes per iteration and adds a
# broadcast of the running total; a scalar loop handles n % 4 leftovers.
# Leaf function, no callee-saved registers touched, no stack frame.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		# i = 0
	xorl	%ecx, %ecx		# running total = 0
	movq	%rdi, %r8
	andq	$-4, %r8		# r8 = n rounded down to a multiple of 4

	cmpq	%r8, %rax		# pre-test: enter vector loop only if i < r8
	jae	.Ltail_test

.Lvec_loop:
	vmovdqu	(%rsi,%rax,8), %ymm0	# ymm0 = [a0, a1 | a2, a3]

	vpslldq	$8, %ymm0, %ymm1	# per-128: [0, a0 | 0, a2]
	vpaddq	%ymm1, %ymm0, %ymm0	# [a0, a0+a1 | a2, a2+a3]

	vpermq	$0x55, %ymm0, %ymm1	# broadcast lane1 (a0+a1) to all 4 lanes
	vpxor	%ymm2, %ymm2, %ymm2
	vpblendd $0xF0, %ymm1, %ymm2, %ymm1 # [0, 0, a0+a1, a0+a1]
	vpaddq	%ymm1, %ymm0, %ymm0	# full local prefixes

	vmovq	%rcx, %xmm3
	vpbroadcastq %xmm3, %ymm3	# broadcast running total
	vpaddq	%ymm3, %ymm0, %ymm0	# add to all 4 lanes

	vmovdqu	%ymm0, (%rdx,%rax,8)	# store out[i..i+3]

	vextracti128 $1, %ymm0, %xmm4	# new running total = lane 3
	vpextrq	$1, %xmm4, %rcx

	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lvec_loop

.Ltail_test:
	cmpq	%rdi, %rax
	jae	.Ldone

.Ltail_loop:
	addq	(%rsi,%rax,8), %rcx	# rcx += a[i]
	movq	%rcx, (%rdx,%rax,8)	# out[i] = rcx
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
