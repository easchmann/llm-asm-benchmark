	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n        rsi = sorted        rdx = q        rcx = keys        r8 = idx
#
# Strategy: the q queries are independent, so 4 queries are processed at a
# time in one 256-bit AVX2 register (4 x 64-bit lanes).  Each lane runs its
# own branchless binary search; vpgatherqq performs the four sorted[mid]
# loads.  A per-lane "active" mask (hi > lo) protects the gather (converged
# lanes would otherwise read sorted[n], out of bounds) and freezes finished
# lanes.  The q % 4 leftover queries use a branchless scalar (cmov) loop.
# Leaf function: no calls; only rbx/r12 are saved.

lower_bound:
	pushq	%rbx
	pushq	%r12

	movq	%rdx, %r10
	andq	$-4, %r10			# qvec = q & -4

	vmovq	%rdi, %xmm10
	vpbroadcastq %xmm10, %ymm10		# ymm10 = { n, n, n, n }

	vpcmpeqd %ymm11, %ymm11, %ymm11
	vpsrlq	$63, %ymm11, %ymm11		# ymm11 = { 1, 1, 1, 1 }

	xorl	%eax, %eax			# t = 0
	testq	%r10, %r10
	jz	.Ltail_check			# q < 4: straight to scalar tail

# ---- vector main loop: 4 queries per group --------------------------------
.Lvec_group:
	vmovdqu	(%rcx,%rax,8), %ymm0		# keys[t .. t+3]
	vpxor	%xmm1, %xmm1, %xmm1		# vlo = 0 (full ymm1 zeroed)
	vmovdqa	%ymm10, %ymm2			# vhi = n

.Lvec_inner:
	vpcmpgtq %ymm1, %ymm2, %ymm6		# active = (vhi > vlo)
	vmovmskpd %ymm6, %r11d			# one sign bit per lane
	testl	%r11d, %r11d
	jz	.Lvec_store			# no active lane: converged

	vpsubq	%ymm1, %ymm2, %ymm3		# hi - lo            (>= 0)
	vpsrlq	$1, %ymm3, %ymm3		# (hi - lo) / 2      (exact)
	vpaddq	%ymm1, %ymm3, %ymm3		# mid = lo + (hi-lo)/2

	vmovdqa	%ymm6, %ymm7			# gather zeroes its mask reg
	vpgatherqq %ymm7, (%rsi,%ymm3,8), %ymm4	# sorted[mid], active lanes only

	vpcmpgtq %ymm4, %ymm0, %ymm5		# upd = (key > sorted[mid])
	vpand	%ymm6, %ymm5, %ymm5		# freeze converged lanes

	vpaddq	%ymm11, %ymm3, %ymm7		# mid + 1
	vpblendvb %ymm5, %ymm7, %ymm1, %ymm1	# lo = upd ? mid+1 : lo
	vpblendvb %ymm5, %ymm2, %ymm3, %ymm2	# hi = upd ? hi    : mid
	jmp	.Lvec_inner

.Lvec_store:
	vmovdqu	%ymm1, (%r8,%rax,8)		# idx[t .. t+3] = vlo
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lvec_group

# ---- scalar tail: q % 4 remaining queries ---------------------------------
.Ltail_check:
	cmpq	%rdx, %rax
	jae	.Ldone

.Ltail_loop:
	movq	(%rcx,%rax,8), %r11		# key
	xorl	%r9d, %r9d			# lo = 0
	movq	%rdi, %r10			# hi = n   (qvec is dead here)
.Ltail_inner:					# entered with lo < hi (n >= 1)
	movq	%r10, %rbx
	subq	%r9, %rbx			# hi - lo
	shrq	$1, %rbx
	addq	%r9, %rbx			# mid = lo + (hi-lo)/2
	leaq	1(%rbx), %r12			# mid + 1
	cmpq	%r11, (%rsi,%rbx,8)		# sorted[mid] vs key
	cmovlq	%r12, %r9			# sorted[mid] <  key -> lo = mid+1
	cmovgeq	%rbx, %r10			# sorted[mid] >= key -> hi = mid
	cmpq	%r10, %r9
	jb	.Ltail_inner
	movq	%r9, (%r8,%rax,8)
	incq	%rax
	cmpq	%rdx, %rax
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
