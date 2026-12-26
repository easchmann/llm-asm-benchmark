# void prefix_sum(long n, const long *a, long *out)
# computes out[i] = a[0] + a[1] + ... + a[i]
#
# System V AMD64: rdi = n, rsi = a, rdx = out
# Uses AVX2: processes 4 elements (4 x qword lanes in a ymm) per iteration,
# computing the in-block prefix sum with lane permutes, then adds the running
# total (carried in broadcast form). The remainder is handled scalarly.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# ymm2 = running total (broadcast to all lanes), starts at 0
	vpxor	%xmm2, %xmm2, %xmm2
	# ymm3 = zero register for lane blending
	vpxor	%xmm3, %xmm3, %xmm3

	# rcx = n / 4   (number of full 4-element blocks)
	# rdi = n % 4   (remainder count for the scalar loop)
	mov	%rdi, %rcx
	shr	$2, %rcx
	and	$3, %rdi

	test	%rcx, %rcx
	jz	.Lscalar_prep

	# ---- vector loop: 4 elements per iteration ----
.Lvec:
	# x = a[i..i+3]
	vmovdqu	(%rsi), %ymm0

	# t1 = [0, a0, a1, a2]  (permute shifts lanes up by one, lane 0 don't-care)
	vpermq	$0x90, %ymm0, %ymm1
	# fix lane 0 to zero:      ymm1 = blend(ymm1, ymm3[0], mask 0x01)
	vpblendd $0x01, %ymm3, %ymm1, %ymm1
	# x = [a0, a0+a1, a1+a2, a2+a3]
	vpaddq	%ymm1, %ymm0, %ymm0

	# t2 = [0, 0, x1_0, x1_1]  (permute shifts lanes up by two)
	vpermq	$0x40, %ymm0, %ymm1
	# fix lanes 0 and 1 to zero
	vpblendd $0x03, %ymm3, %ymm1, %ymm1
	# x = full in-block prefix sums
	vpaddq	%ymm1, %ymm0, %ymm0

	# add running total of previous blocks
	vpaddq	%ymm2, %ymm0, %ymm0
	# store result
	vmovdqu	%ymm0, (%rdx)
	# new running total = broadcast of last lane
	vpermq	$0xFF, %ymm0, %ymm2

	add	$32, %rsi
	add	$32, %rdx
	dec	%rcx
	jnz	.Lvec

.Lscalar_prep:
	# move scalar running total from broadcast lane into a GPR
	vmovq	%xmm2, %r8

	# ---- scalar loop: 0..3 remaining elements ----
.Lscalar:
	test	%rdi, %rdi
	jz	.Ldone
	add	(%rsi), %r8
	mov	%r8, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
