/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each t: idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
 * (leftmost position for duplicates, "hi = mid" on equality).
 *
 * AVX2 main path: 4 queries per group, lo/hi kept per YMM lane,
 * vpgatherqq fetches sorted[mid] for all 4 lanes.  Iteration count is
 * fixed at bsr(n)+1 = floor(log2 n) + 1, which guarantees convergence
 * (each step at least halves hi-lo).  Lanes that converge early are
 * stable:
 *   - answer c < n: sorted[c] >= key, so the predicate is false and
 *     lo = hi = c is preserved;
 *   - answer n: mid is clamped to n-1, sorted[n-1] < key, so lo becomes
 *     clamp(mid)+1 = n and hi stays n.
 * The clamp also guarantees every gather index lies in [0, n-1], so
 * sorted[n] is never read.  Scalar cmov-based tail for q mod 4 keys.
 *
 * Callee-saved register use:
 *   rbx = t (group index), r12 = keys, r13 = idx, r14 = n, r15 = sorted
 *   r10 = iters (clobbered once in the tail, after the vector part)
 *   r11 = inner countdown / tail scratch
 *   rdx = q (kept as loop bound)
 * YMM: ymm0 lo, ymm1 hi, ymm2 keys, ymm3 mid/index, ymm4 gather mask,
 *      ymm5 gathered, ymm6 cond, ymm7 all-ones, ymm8 one, ymm9 mid+1,
 *      ymm10 n-1, ymm11 clamp mask.
 */
	.text
	.p2align	4
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r15		# r15 = sorted
	movq	%rcx, %r12		# r12 = keys
	movq	%r8,  %r13		# r13 = idx
					# rdx = q stays put

	# iters = bsr(n) + 1 = floor(log2(n)) + 1   (n >= 1, so bsr is defined)
	bsrq	%r14, %r10
	incq	%r10

	# vector constants
	vpcmpeqd	%ymm7, %ymm7, %ymm7	# ymm7 = all ones (gather mask source)
	movl	$1, %eax
	vmovq	%rax, %xmm8
	vpbroadcastq	%xmm8, %ymm8		# ymm8 = 1 per qword lane
	leaq	-1(%r14), %rax
	vmovq	%rax, %xmm10
	vpbroadcastq	%xmm10, %ymm10		# ymm10 = n-1 per qword lane

	xorl	%ebx, %ebx			# t = 0

	# ================= vector part: 4 keys at a time =================
.Lvec_outer:
	leaq	4(%rbx), %rax
	cmpq	%rax, %rdx
	jb	.Ltail				# fewer than 4 keys remain

	vpxor	%ymm0, %ymm0, %ymm0		# lo = 0 (all lanes)
	vmovq	%r14, %xmm1
	vpbroadcastq	%xmm1, %ymm1		# hi = n (all lanes)
	vmovdqu	(%r12,%rbx,8), %ymm2		# keys[t..t+3]
	movq	%r10, %r11			# inner trip count = iters

	.p2align	4
.Lvec_inner:
	# mid = (lo + hi) >> 1   (lo+hi <= 2n, logical shift is fine)
	vpaddq	%ymm1, %ymm0, %ymm3
	vpsrlq	$1, %ymm3, %ymm3
	# clamp mid to n-1 (only lanes converged at n have mid == n)
	vpcmpgtq	%ymm10, %ymm3, %ymm11		# mask = (mid > n-1) signed
	vpblendvb	%ymm11, %ymm10, %ymm3, %ymm3	# mid = mask ? n-1 : mid
	# gather sorted[mid] for the 4 lanes (indices in [0, n-1])
	vmovdqa	%ymm7, %ymm4			# reload mask (gather zeroes it)
	vpgatherqq	%ymm4, (%r15,%ymm3,8), %ymm5
	# cond = (sorted[mid] < key) == (key > sorted[mid]), signed qword
	vpcmpgtq	%ymm5, %ymm2, %ymm6
	# mid + 1
	vpaddq	%ymm8, %ymm3, %ymm9
	# classic step: cond ? (lo = mid+1, hi = hi) : (lo = lo, hi = mid)
	vpblendvb	%ymm6, %ymm9, %ymm0, %ymm0	# lo = cond ? mid+1 : lo
	vpblendvb	%ymm6, %ymm1, %ymm3, %ymm1	# hi = cond ? hi : mid
	decq	%r11
	jnz	.Lvec_inner

	vmovdqu	%ymm0, (%r13,%rbx,8)		# idx[t..t+3] = lo (converged)
	addq	$4, %rbx
	jmp	.Lvec_outer

	# ================= scalar tail: q mod 4 keys (0..3) =================
.Ltail:
	cmpq	%rbx, %rdx
	jbe	.Lout
	movq	(%r12,%rbx,8), %r10		# key = keys[t]
	xorl	%eax, %eax			# lo = 0
	movq	%r14, %r9			# hi = n
.Ltail_inner:
	cmpq	%r9, %rax
	jae	.Ltail_store			# exit when lo >= hi
	leaq	(%rax,%r9), %rdi
	shrq	$1, %rdi			# mid = (lo + hi) >> 1, mid < hi <= n
	movq	(%r15,%rdi,8), %rsi		# val = sorted[mid]
	leaq	1(%rdi), %r11			# mid + 1
	cmpq	%r10, %rsi			# compares val - key (signed flags)
	cmovl	%r11, %rax			# val <  key -> lo = mid + 1
	cmovge	%rdi, %r9			# val >= key -> hi = mid
	jmp	.Ltail_inner
.Ltail_store:
	movq	%rax, (%r13,%rbx,8)
	incq	%rbx
	jmp	.Ltail

.Lout:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
