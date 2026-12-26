	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rcx, %r12		# current keys pointer
	movq	%r8,  %r13		# current idx pointer
	movq	%rdx, %r14		# keys remaining

	cmpq	$4, %r14
	jb	.Ltail_test

	# YMM7 = four qword lanes containing 1.
	vpcmpeqd	%ymm7, %ymm7, %ymm7
	vpsrlq	$63, %ymm7, %ymm7

.Lvector_batch:
	vmovdqu	(%r12), %ymm0		# four keys
	vpxor	%ymm1, %ymm1, %ymm1	# lo = 0
	vmovq	%rdi, %xmm2
	vpbroadcastq	%xmm2, %ymm2	# hi = n

.Lvector_search:
	# YMM3 = active lanes, where hi > lo.
	vpcmpgtq	%ymm1, %ymm2, %ymm3
	vptest	%ymm3, %ymm3
	jz	.Lvector_done

	# mid = lo + ((hi - lo) >> 1).
	vpsubq	%ymm1, %ymm2, %ymm4
	vpsrlq	$1, %ymm4, %ymm4
	vpaddq	%ymm1, %ymm4, %ymm4

	# Use index zero on inactive lanes so every gather address is valid.
	vpand	%ymm3, %ymm4, %ymm8
	vpcmpeqd	%ymm11, %ymm11, %ymm11
	vpgatherqq	%ymm11, (%rsi,%ymm8,8), %ymm5

	# Right-moving mask: active && key > sorted[mid].
	vpcmpgtq	%ymm5, %ymm0, %ymm6
	vpand	%ymm3, %ymm6, %ymm6

	# On right-moving lanes, lo = mid + 1.
	vpaddq	%ymm7, %ymm4, %ymm8
	vpxor	%ymm1, %ymm8, %ymm9
	vpand	%ymm6, %ymm9, %ymm9
	vpxor	%ymm9, %ymm1, %ymm1

	# On other active lanes, hi = mid.  The comparison mask is a
	# subset of the active mask, so active ^ right gives these lanes.
	vpxor	%ymm6, %ymm3, %ymm10
	vpxor	%ymm2, %ymm4, %ymm9
	vpand	%ymm10, %ymm9, %ymm9
	vpxor	%ymm9, %ymm2, %ymm2

	jmp	.Lvector_search

.Lvector_done:
	vmovdqu	%ymm1, (%r13)
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r14
	cmpq	$4, %r14
	jae	.Lvector_batch

.Ltail_test:
	testq	%r14, %r14
	jz	.Lreturn

.Lscalar_key:
	movq	(%r12), %r11		# key
	xorl	%eax, %eax		# lo = 0
	movq	%rdi, %r9		# hi = n

.Lscalar_search:
	cmpq	%r9, %rax
	jge	.Lscalar_store

	movq	%r9, %r10
	subq	%rax, %r10
	shrq	$1, %r10
	addq	%rax, %r10		# mid

	movq	(%rsi,%r10,8), %rdx
	cmpq	%r11, %rdx
	jl	.Lscalar_right		# sorted[mid] < key

	movq	%r10, %r9		# hi = mid
	jmp	.Lscalar_search

.Lscalar_right:
	leaq	1(%r10), %rax		# lo = mid + 1
	jmp	.Lscalar_search

.Lscalar_store:
	movq	%rax, (%r13)
	addq	$8, %r12
	addq	$8, %r13
	decq	%r14
	jne	.Lscalar_key

.Lreturn:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
