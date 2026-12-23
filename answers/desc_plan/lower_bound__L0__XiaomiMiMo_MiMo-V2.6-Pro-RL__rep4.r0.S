	.text
	.globl	lower_bound
	.type	lower_bound, @function

lower_bound:
	# SysV: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	movq	%rdi, %r9		# r9 = n
	bsrq	%rdi, %rax		# rax = floor(log2(n)), n >= 1
	leaq	1(%rax), %r11		# r11 = k = bitlen(n) = loop trip count

	# Constants (all lanes): ymm8 = 1, ymm9 = n-1, ymm11 = n
	vpcmpeqd %ymm8, %ymm8, %ymm8
	vpsrlq	$63, %ymm8, %ymm8	# 1 per quadword lane
	leaq	-1(%r9), %rax
	vpbroadcastq %rax, %ymm9
	vpbroadcastq %r9, %ymm11

	cmpq	$4, %rdx
	jb	.Lscl_start

	# ---- vector path: 4 queries per iteration -------------------------
.Lvec_outer:
	vmovdqu	(%rcx), %ymm3		# 4 keys (lane i = query 4g+i)
	vpxor	%ymm0, %ymm0, %ymm0	# lo = 0
	vmovdqa	%ymm11, %ymm1		# hi = n
	movq	%r11, %rax		# k iterations

.Lvec_inner:
	vpsubq	%ymm0, %ymm1, %ymm6	# gap = hi - lo
	vpsrlq	$1, %ymm6, %ymm6
	vpaddq	%ymm6, %ymm0, %ymm2	# mid = lo + gap/2

	# clamp gather index to [0, n-1]  (min(_,n-1) via compare+select;
	# vpminsq would be AVX-512VL so it is not used)
	vpcmpgtq %ymm9, %ymm2, %ymm10		# (mid > n-1)
	vpblendvb %ymm10, %ymm9, %ymm2, %ymm10	# index = clamp(mid)

	# gather sorted[] for the 4 lanes
	vpcmpeqd %ymm5, %ymm5, %ymm5		# mask = all ones
	vpgatherqq %ymm5, (%rsi, %ymm10, 8), %ymm4

	vpcmpgtq %ymm4, %ymm3, %ymm5		# mf = (sorted[mid] < key)
	vpaddq	%ymm8, %ymm2, %ymm6		# mid + 1
	vpblendvb %ymm5, %ymm6, %ymm0, %ymm0	# lo = mf ? mid+1 : lo
	vpblendvb %ymm5, %ymm1, %ymm2, %ymm1	# hi = mf ? hi   : mid

	decq	%rax
	jnz	.Lvec_inner

	vmovdqu	%ymm0, (%r8)		# store 4 answers
	addq	$32, %rcx
	addq	$32, %r8
	subq	$4, %rdx
	cmpq	$4, %rdx
	jae	.Lvec_outer

	# ---- scalar tail: q & 3 queries ----------------------------------
.Lscl_start:
	testq	%rdx, %rdx
	jz	.Ldone

.Lscl_query:
	movq	(%rcx), %rdi		# key
	xorq	%r10, %r10		# lo = 0
	movq	%r9, %rax		# hi = n

.Lscl_loop:				# do { ... } while (lo < hi)
	movq	%rax, %r11
	subq	%r10, %r11
	shrq	%r11
	addq	%r10, %r11		# mid = lo + (hi-lo)/2

	cmpq	%rdi, (%rsi, %r11, 8)	# flags = sorted[mid] - key
	cmovgeq	%r11, %rax		# hi = mid   if sorted[mid] >= key
	leaq	1(%r11), %r11		# mid + 1   (LEA preserves flags)
	cmovlq	%r11, %r10		# lo = mid+1 if sorted[mid] < key

	cmpq	%rax, %r10
	jb	.Lscl_loop		# while (lo < hi)

.Lscl_store:
	movq	%r10, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lscl_query

.Ldone:
	vzeroupper
	ret

	.size	lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
