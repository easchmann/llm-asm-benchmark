	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Vectorized across keys: 4 independent binary searches, one per 64-bit
# lane of a YMM register. Each lane keeps [lo, hi), mid = lo + (hi-lo)/2,
# and the rule  sorted[mid] < key ? lo = mid+1 : hi = mid.  Per-lane masks
# exclude finished lanes from gathers, so no out-of-bounds load can happen.

lower_bound:
	movq	%rdx, %r10
	andq	$-4, %r10		# r10 = q4 = q rounded down to a multiple of 4

	vpcmpeqd %ymm8, %ymm8, %ymm8
	vpsrlq	$63, %ymm8, %ymm8	# ymm8 = 1 in every lane

	vmovq	%rdi, %xmm9
	vpbroadcastq %xmm9, %ymm9	# ymm9 = n in every lane

	xorl	%r9d, %r9d		# r9 = i = 0
	cmpq	%r10, %r9
	jge	.Ltail			# skip main loop if q < 4

	.p2align 4
.Lmain_loop:
	vmovdqu	(%rcx,%r9,8), %ymm0	# ymm0 = keys[i..i+3]
	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = lo = 0
	vmovdqa	%ymm9, %ymm2		# ymm2 = hi = n

	.p2align 4
.Lsearch_main:
	vpsubq	%ymm1, %ymm2, %ymm3
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3	# ymm3 = mid = lo + ((hi - lo) >> 1)
	vpcmpgtq %ymm1, %ymm2, %ymm4	# ymm4 = active = (hi > lo), signed
	vtestpd	%ymm4, %ymm4
	jz	.Lstore_main		# no active lane -> done
	vmovdqa	%ymm4, %ymm11		# gather mask (vpgatherqq zeroes it)
	vpgatherqq %ymm11, (%rsi,%ymm3,8), %ymm5
					# ymm5 = sorted[mid] on active lanes only;
					# lo < hi <= n  =>  0 <= mid <= n-1, in bounds
	vpcmpgtq %ymm5, %ymm0, %ymm6	# ymm6 = (key > sorted[mid]) = (sorted[mid] < key)
	vpand	%ymm4, %ymm6, %ymm6	# cond &= active (masked lanes hold stale data)
	vpaddq	%ymm8, %ymm3, %ymm7	# ymm7 = mid + 1
	vblendvpd %ymm6, %ymm7, %ymm1, %ymm1	# lo = cond ? mid+1 : lo
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm2	# hi = cond ? hi    : mid
	jmp	.Lsearch_main

.Lstore_main:
	vmovdqu	%ymm1, (%r8,%r9,8)	# idx[i..i+3] = lo
	addq	$4, %r9
	cmpq	%r10, %r9
	jl	.Lmain_loop

.Ltail:
	movq	%rdx, %rax
	subq	%r10, %rax		# rax = rem = q - q4, in {0,1,2,3}
	jz	.Ldone

	# Lane group mask: lanes 0..rem-1 = -1, rest = 0, loaded from a
	# constant table at offset 8*(4-rem) = 32 - 8*rem.
	leaq	.Lmasktable(%rip), %r11
	shlq	$3, %rax		# rax = 8*rem
	negq	%rax			# rax = -8*rem
	vmovdqu	32(%r11,%rax), %ymm10	# ymm10 = group mask

	vpmaskmovq (%rcx,%r9,8), %ymm10, %ymm0	# load rem keys, no access past keys[q-1]
	vpxor	%ymm1, %ymm1, %ymm1	# lo = 0
	vmovdqa	%ymm9, %ymm2		# hi = n

	.p2align 4
.Lsearch_tail:
	vpsubq	%ymm1, %ymm2, %ymm3
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3	# mid
	vpcmpgtq %ymm1, %ymm2, %ymm4	# active = (hi > lo)
	vtestpd	%ymm4, %ymm4
	jz	.Lstore_tail
	vmovdqa	%ymm4, %ymm11
	vpgatherqq %ymm11, (%rsi,%ymm3,8), %ymm5
	vpcmpgtq %ymm5, %ymm0, %ymm6	# (sorted[mid] < key)
	vpand	%ymm4, %ymm6, %ymm6
	vpaddq	%ymm8, %ymm3, %ymm7	# mid + 1
	vblendvpd %ymm6, %ymm7, %ymm1, %ymm1	# lo = cond ? mid+1 : lo
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm2	# hi = cond ? hi    : mid
	jmp	.Lsearch_tail

.Lstore_tail:
	vpmaskmovq %ymm1, %ymm10, (%r8,%r9,8)	# store rem results, no write past idx[q-1]

.Ldone:
	vzeroupper
	ret
	.size	lower_bound, .-lower_bound

	.section .rodata
.Lmasktable:
	.quad	-1, -1, -1, -1
	.quad	0, 0, 0, 0

	.section .note.GNU-stack,"",@progbits
