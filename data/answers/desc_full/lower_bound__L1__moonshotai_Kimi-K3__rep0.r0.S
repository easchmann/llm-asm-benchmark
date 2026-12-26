# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# idx[t] = smallest i in [0,n] with i == n || sorted[i] >= keys[t]
#        = number of elements of sorted strictly less than keys[t]
#
# Main loop: 4 queries at a time with an AVX2 branchless binary search
# (vpgatherqq for the middle-element probes, lanes masked once their
# interval has converged).  Remaining queries use a branchless scalar
# (cmov) binary search.
	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx
	pushq	%r12
	xorl	%r9d, %r9d			# t = 0

	vpcmpeqd %ymm7, %ymm7, %ymm7		# all-ones (-1), used as +1 via sub
	vmovq	%rdi, %xmm8
	vpbroadcastq %xmm8, %ymm8		# ymm8 = n in all four lanes

.Louter_vec:
	movq	%rdx, %rax
	subq	%r9, %rax			# queries remaining
	cmpq	$4, %rax
	jl	.Louter_scalar

	vmovdqu	(%rcx,%r9,8), %ymm0		# ymm0 = keys[t..t+3]
	vpxor	%ymm1, %ymm1, %ymm1		# ymm1 = lo = 0 (all lanes)
	vmovdqa	%ymm8, %ymm2			# ymm2 = hi = n (all lanes)

.Lsearch_vec:
	vpcmpgtq %ymm1, %ymm2, %ymm3		# active = (hi > lo) per lane
	vptest	%ymm3, %ymm3
	jz	.Lstore_vec			# no lane still searching
	vpsubq	%ymm1, %ymm2, %ymm4
	vpsrlq	$1, %ymm4, %ymm4
	vpaddq	%ymm1, %ymm4, %ymm4		# mid = lo + (hi - lo)/2
	vmovdqa	%ymm3, %ymm6			# gather mask = active lanes only
	vpgatherqq %ymm6, (%rsi,%ymm4,8), %ymm5	# ymm5 = sorted[mid] (active lanes)
	vpcmpgtq %ymm5, %ymm0, %ymm6		# cond = (sorted[mid] < key)
	vpand	%ymm3, %ymm6, %ymm6		# cond &= active
	vpsubq	%ymm7, %ymm4, %ymm9		# mid + 1
	vpblendvb %ymm6, %ymm9, %ymm1, %ymm1	# lo = cond       ? mid+1 : lo
	vpandn	%ymm3, %ymm6, %ymm10		# active & ~cond
	vpblendvb %ymm10, %ymm4, %ymm2, %ymm2	# hi = active&~cond ? mid : hi
	jmp	.Lsearch_vec

.Lstore_vec:
	vmovdqu	%ymm1, (%r8,%r9,8)		# idx[t..t+3] = lo
	addq	$4, %r9
	jmp	.Louter_vec

.Louter_scalar:
	cmpq	%rdx, %r9
	jae	.Ldone
	movq	(%rcx,%r9,8), %rax		# rax = keys[t]
	xorl	%r10d, %r10d			# lo = 0
	movq	%rdi, %r11			# hi = n   (n >= 1, so lo < hi)
.Lsearch_scalar:
	movq	%r11, %rbx
	subq	%r10, %rbx
	shrq	$1, %rbx
	addq	%r10, %rbx			# mid = lo + (hi - lo)/2
	cmpq	%rax, (%rsi,%rbx,8)		# flags: sorted[mid] - key
	leaq	1(%rbx), %r12
	cmovl	%r12, %r10			# sorted[mid] <  key -> lo = mid+1
	cmovge	%rbx, %r11			# sorted[mid] >= key -> hi = mid
	cmpq	%r10, %r11
	ja	.Lsearch_scalar			# while hi > lo
	movq	%r10, (%r8,%r9,8)		# idx[t] = lo
	addq	$1, %r9
	jmp	.Louter_scalar

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
