	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
	vpxor	%xmm0, %xmm0, %xmm0	# ymm0 = carried sum, broadcast across lanes (starts at 0)
	vpxor	%xmm7, %xmm7, %xmm7	# ymm7 = all zeros (used by blends)
	xorl	%ecx, %ecx		# i = 0
	movq	%rdi, %r8
	andq	$-4, %r8		# r8 = n rounded down to a multiple of 4
	je	.Ltail			# n < 4: scalar loop only

	# Process 4 elements per iteration:
	#   v = [v0 v1 v2 v3]
	#   t = v + (v shifted up 1)  = [v0, v0+v1, v1+v2, v2+v3]
	#   p = t + (t shifted up 2)  = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]
	# then add the carried sum to all lanes.
	# AT&T vpblendd: dest = (imm bit) ? first reg : second reg, so the
	# immediates below have 1-bits on the lanes that must become zero.
	.p2align 4
.Lvec:
	vmovdqu	(%rsi,%rcx,8), %ymm1		# v
	vpermq	$0x90, %ymm1, %ymm2		# [v0 v0 v1 v2]
	vpblendd $0x03, %ymm7, %ymm2, %ymm2	# [0  v0 v1 v2]  (v shifted up 1 element)
	vpaddq	%ymm2, %ymm1, %ymm1		# t = [v0, v0+v1, v1+v2, v2+v3]
	vpermq	$0x40, %ymm1, %ymm2		# [t0 t0 t0 t1]
	vpblendd $0x0F, %ymm7, %ymm2, %ymm2	# [0  0  t0 t1]  (t shifted up 2 elements)
	vpaddq	%ymm2, %ymm1, %ymm1		# in-vector prefix sums
	vpaddq	%ymm0, %ymm1, %ymm1		# add carried sum to all lanes
	vmovdqu	%ymm1, (%rdx,%rcx,8)
	vpermq	$0xFF, %ymm1, %ymm0		# new carry = last prefix, broadcast
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvec

.Ltail:
	vmovq	%xmm0, %rax		# running sum in a scalar register
	cmpq	%rdi, %rcx
	jae	.Ldone
	.p2align 4
.Lscalar:
	addq	(%rsi,%rcx,8), %rax
	movq	%rax, (%rdx,%rcx,8)
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
