	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
	vpxor	%xmm0, %xmm0, %xmm0	# ymm0 = running carry, broadcast (starts at 0)
	vpxor	%xmm7, %xmm7, %ymm7	# ymm7 = all-zero register for blends
	xorl	%ecx, %ecx		# i = 0
	movq	%rdi, %r8
	andq	$-4, %r8		# n rounded down to a multiple of 4
	je	.Ltail			# n < 4: skip vector loop

	# Process 4 elements per iteration:
	#   v = [v0 v1 v2 v3]
	#   prefix(v) = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]
	# via two shift-and-add steps, then add the carried sum.
	.p2align 4
.Lvec:
	vmovdqu	(%rsi,%rcx,8), %ymm1		# v
	vpermq	$0x90, %ymm1, %ymm2		# [v0 v0 v1 v2]
	vpblendd $0x03, %ymm7, %ymm2, %ymm2	# [0  v0 v1 v2]  (shift left 1 elem)
	vpaddq	%ymm2, %ymm1, %ymm1		# t = [v0, v0+v1, v1+v2, v2+v3]
	vpermq	$0x40, %ymm1, %ymm2		# [t0 t0 t0 t1]
	vpblendd $0x0F, %ymm7, %ymm2, %ymm2	# [0  0  t0 t1]  (shift left 2 elems)
	vpaddq	%ymm2, %ymm1, %ymm1		# in-vector prefix sums
	vpaddq	%ymm0, %ymm1, %ymm1		# add carried sum to all lanes
	vmovdqu	%ymm1, (%rdx,%rcx,8)
	vpermq	$0xFF, %ymm1, %ymm0		# new carry = last prefix, broadcast
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvec

.Ltail:
	vmovq	%xmm0, %rax		# carry into a scalar register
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
