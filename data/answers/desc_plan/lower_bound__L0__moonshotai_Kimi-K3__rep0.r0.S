	.file	"lower_bound.S"
	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n /* rdi */, const long *sorted /* rsi */,
#                  long q /* rdx */, const long *keys /* rcx */,
#                  long *idx /* r8 */)
#
# AVX2 implementation: four independent binary searches per 256-bit vector.
# Register use (all caller-saved; no stack frame, no calls):
#   ymm0 = 4 keys            ymm1 = lo          ymm2 = hi
#   ymm3 = mid (gather idx)  ymm4 = sorted[mid] ymm5 = active mask (hi > lo)
#   ymm6 = condition mask    ymm7 = scratch     ymm8 = {1,1,1,1}
#   ymm9 = iota {0,1,2,3}    ymm10 = tail lane mask
#   r9 = group index (elems) r10 = q & -4       r11 = q & 3, rax = scratch

	# One parallel binary search until every lane has lo == hi.
	.macro	BSEARCH
1:	vpcmpgtq	%ymm1, %ymm2, %ymm5	# active lanes: hi > lo
	vpmovmskb	%ymm5, %eax
	test	%eax, %eax
	je	2f				# all lanes converged
	vpsubq	%ymm1, %ymm2, %ymm3		# hi - lo   (>= 0)
	vpsrlq	$1, %ymm3, %ymm3		# (hi - lo) / 2
	vpaddq	%ymm1, %ymm3, %ymm3		# mid = lo + (hi-lo)/2
	vmovdqa	%ymm5, %ymm7			# save mask (gather zeroes it)
	vpgatherqq	%ymm5, (%rsi,%ymm3,8), %ymm4	# sorted[mid] per lane
	vpcmpgtq	%ymm4, %ymm0, %ymm6	# key > sorted[mid]  (signed)
	vpand	%ymm7, %ymm6, %ymm6		# freeze inactive lanes
	vpaddq	%ymm8, %ymm3, %ymm7		# mid + 1
	vpblendvb	%ymm6, %ymm7, %ymm1, %ymm1	# lo = cond ? mid+1 : lo
	vpblendvb	%ymm6, %ymm3, %ymm2, %ymm2	# hi = cond ? mid : hi
	jmp	1b
2:
	.endm

lower_bound:
	# ymm8 = broadcast(1)
	mov	$1, %rax
	vmovq	%rax, %xmm8
	vpbroadcastq	%xmm8, %ymm8
	# ymm9 = {0,1,2,3}
	vmovdqa	iota(%rip), %ymm9
	# r10 = q rounded down to a multiple of 4
	mov	%rdx, %r10
	and	$-4, %r10
	xor	%r9d, %r9d

# ---- main loop: groups of 4 keys --------------------------------------
.Lmain:
	cmp	%r9, %r10
	je	.Ltail_setup
	vmovdqu	(%rcx,%r9,8), %ymm0		# keys[i .. i+3]
	vpxor	%ymm1, %ymm1, %ymm1		# lo = 0
	vmovq	%rdi, %xmm2
	vpbroadcastq	%xmm2, %ymm2		# hi = n
	BSEARCH
	vmovdqu	%ymm1, (%r8,%r9,8)		# idx[i .. i+3] = lo
	add	$4, %r9
	jmp	.Lmain

# ---- tail: remaining q & 3 keys via masked vector pass -----------------
.Ltail_setup:
	mov	%rdx, %r11
	sub	%r10, %r11			# remainder, 0..3
	test	%r11, %r11
	je	.Ldone
	vmovq	%r11, %xmm10
	vpbroadcastq	%xmm10, %ymm10
	vpcmpgtq	%ymm9, %ymm10, %ymm10	# lane mask = (rem > iota)
	vpmaskmovq	(%rcx,%r10,8), %ymm10, %ymm0	# masked key load
	vpxor	%ymm1, %ymm1, %ymm1		# lo = 0
	vmovq	%rdi, %xmm2
	vpbroadcastq	%xmm2, %ymm2		# hi = n
	BSEARCH
	vpmaskmovq	%ymm1, %ymm10, (%r8,%r10,8)	# masked store

.Ldone:
	vzeroupper
	ret
	.size	lower_bound, .-lower_bound

	.section .rodata
	.p2align 5
iota:	.quad	0, 1, 2, 3

	.section .note.GNU-stack,"",@progbits
