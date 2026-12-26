/* lower_bound.S
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 *   idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }
 *
 * Because sorted is non-decreasing, that index equals the number of
 * elements strictly less than the key.  Each key is processed with
 * the classic branchless power-of-two binary search:
 *
 *     res  = 0
 *     step = greatest power of two <= n          (n >= 1)
 *     while (step) {
 *         cand = res + step
 *         if (cand <= n && sorted[cand-1] < key) res = cand;
 *         step >>= 1;
 *     }
 *
 * Four searches run in parallel with AVX2 (VPGATHERQQ loads); the
 * remaining q & 3 keys use a scalar CMOV version of the same loop.
 *
 * Assumption: 2*n < 2^63 (true for any array that can physically
 * exist), so that cand <= 2n never overflows the signed compares.
 *
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys,
 * r8 = idx.  Clobbers only caller-saved regs + rbx/r12/r13 (saved).
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function

lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rcx, %r10		# r10 = keys cursor
	movq	%r8, %r11		# r11 = idx cursor

	bsrq	%rdi, %rcx		# rcx = floor(log2(n))        (n >= 1)
	leaq	1(%rcx), %rax		# rax = step count = floor(log2(n)) + 1
	movl	$1, %r9d
	shlq	%cl, %r9		# r9 = bit = 2^floor(log2(n))

	movq	%rdx, %r12
	andq	$-4, %r12		# 4 * (q/4)
	leaq	(%r10,%r12,8), %r12	# r12 = &keys[q & -4]   (vector end)
	leaq	(%r10,%rdx,8), %r13	# r13 = &keys[q]        (scalar end)

	vpcmpeqd %ymm8, %ymm8, %ymm8	# ymm8 = all-ones lanes (qword value -1)
	vmovq	%rdi, %xmm0
	vpbroadcastq %xmm0, %ymm3	# ymm3 = [n,  n,  n,  n ]
	vmovq	%r9, %xmm0
	vpbroadcastq %xmm0, %ymm9	# ymm9 = [bit,bit,bit,bit]

	# ---------------- vector part: floor(q/4) groups of 4 keys ----
.Lvloop:
	cmpq	%r12, %r10
	jae	.Lvloop_end

	vmovdqu	(%r10), %ymm0		# ymm0 = the 4 keys
	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = res  = 0
	vmovdqa	%ymm9, %ymm2		# ymm2 = step = bit
	movl	%eax, %ecx		# inner step counter

.Lstep:
	vpaddq	%ymm2, %ymm1, %ymm4	# cand = res + step
	vpcmpgtq %ymm3, %ymm4, %ymm6	# m1   = (cand > n)
	vpandn	%ymm8, %ymm6, %ymm7	# mask = ~m1 & ones    (cand <= n)
	vpaddq	%ymm8, %ymm4, %ymm4	# idx  = cand - 1   (ones vector is -1)
	# gathers sorted[cand-1] for masked lanes only; masked-off lanes
	# cause no memory access (fault suppression), so their out of
	# range indices are harmless. The mask reg is zeroed by the
	# instruction; m1 in ymm6 suppresses inactive lanes below.
	vpgatherqq %ymm7, (%rsi,%ymm4,8), %ymm5
	vpcmpgtq %ymm5, %ymm0, %ymm7	# pred = (sorted[idx] < key)
	vpandn	%ymm7, %ymm6, %ymm6	# cond = ~m1 & pred
	vpand	%ymm2, %ymm6, %ymm6	# cond ? step : 0
	vpaddq	%ymm6, %ymm1, %ymm1	# res += addend
	vpsrlq	$1, %ymm2, %ymm2	# step >>= 1
	decl	%ecx
	jne	.Lstep

	vmovdqu	%ymm1, (%r11)		# store 4 results
	addq	$32, %r10
	addq	$32, %r11
	jmp	.Lvloop

	# ---------------- scalar tail: q & 3 keys ----------------------
.Lvloop_end:
.Lsloop:
	cmpq	%r13, %r10
	jae	.Lout

	movq	(%r10), %rbx		# rbx = key
	xorl	%r12d, %r12d		# res = 0   (r12 free: vector loop done)
	movq	%r9, %rcx		# step = bit

.Lsstep:
	leaq	(%r12,%rcx), %rdx	# cand = res + step
	leaq	-8(%rsi,%rdx,8), %rax	# &sorted[cand-1]
	cmpq	%rdi, %rdx		# cand ? n  (signed)
	cmovg	%rsi, %rax		# cand > n: probe sorted[0] instead (valid, n>=1)
	setle	%r8b			# c1 = (cand <= n)  (cmov kept flags)
	cmpq	(%rax), %rbx		# key ? sorted[cand-1]
	setg	%al			# c2 = (sorted[cand-1] < key)
	andb	%r8b, %al		# ZF = !(c1 & c2)
	cmovne	%rdx, %r12		# res = cand iff c1 && c2
	shrq	$1, %rcx
	jne	.Lsstep

	movq	%r12, (%r11)
	addq	$8, %r10
	addq	$8, %r11
	jmp	.Lsloop

.Lout:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
