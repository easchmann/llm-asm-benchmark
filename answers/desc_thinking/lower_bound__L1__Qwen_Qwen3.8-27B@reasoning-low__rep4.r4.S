	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	sub	$32, %rsp

	mov	%rdi, %r15		# r15 = n
	mov	%rsi, %r12		# r12 = sorted
	mov	%rdx, %r14		# r14 = q
	mov	%rcx, %r13		# r13 = keys
	# %r8 = idx

	# Precompute ymm8 = [1,1,1,1]
	movabs	$1, %rax
	vmovq	%rax, %xmm8
	vpbroadcastq	%xmm8, %ymm8

	# r10 = bsr(n): number of main-loop iterations
	mov	%r15, %rax
	bsr	%rax, %rax
	mov	%rax, %r10

	xor	%r9, %r9		# r9 = t = 0

	.p2align 6
.Louter:
	cmp	%r14, %r9
	jge	.Lend

	# Check if at least 4 queries remain
	lea	4(%r9), %rax
	cmp	%r14, %rax
	jb	.Ltail

	# ===== SIMD: process 4 queries at a time =====
	vmovdqu	(%r13, %r9, 8), %ymm0		# ymm0 = keys[t..t+3]

	# lo = [0,0,0,0] (ymm1), hi = [n,n,n,n] (ymm2)
	vpxor	%ymm1, %ymm1, %ymm1
	mov	%r15, %rax
	vmovq	%rax, %xmm2
	vpbroadcastq	%xmm2, %ymm2

	# Main loop: bsr(n) iterations
	mov	%r10, %rax

.Linner:
	# mid = (lo + hi) >> 1
	vpaddq	%ymm1, %ymm2, %ymm3
	vpsrlq	$1, %ymm3, %ymm3

	# Load sorted[mid] for each lane via stack buffer
	vpermq	$0x00, %ymm3, %ymm5
	vmovq	%ymm5, %rax
	mov	(%r12, %rax, 8), %r11
	mov	%r11, (%rsp)

	vpermq	$0x11, %ymm3, %ymm5
	vmovq	%ymm5, %rax
	mov	(%r12, %rax, 8), %r11
	mov	%r11, 8(%rsp)

	vpermq	$0x22, %ymm3, %ymm5
	vmovq	%ymm5, %rax
	mov	(%r12, %rax, 8), %r11
	mov	%r11, 16(%rsp)

	vpermq	$0x33, %ymm3, %ymm5
	vmovq	%ymm5, %rax
	mov	(%r12, %rax, 8), %r11
	mov	%r11, 24(%rsp)

	vmovdqu	(%rsp), %ymm4

	# mask = (key > gathered) -> all-1s or all-0s
	vpcmpgtq	%ymm4, %ymm0, %ymm5

	# hi = (mask & old_hi) | (~mask & mid)
	vpand	%ymm5, %ymm2, %ymm6
	vpandn	%ymm5, %ymm3, %ymm7
	vpor	%ymm6, %ymm7, %ymm2

	# lo = (mask & (mid+1)) | (~mask & old_lo)
	vpaddq	%ymm8, %ymm3, %ymm7
	vpand	%ymm5, %ymm7, %ymm6
	vpandn	%ymm5, %ymm1, %ymm1
	vpor	%ymm6, %ymm1, %ymm1

	dec	%rax
	jnz	.Linner

	# Final step: range is 0 or 1
	vpaddq	%ymm1, %ymm2, %ymm3
	vpsrlq	$1, %ymm3, %ymm3

	# Clamp mid to n-1 so load is always in-bounds
	mov	%r15, %rax
	dec	%rax
	vmovq	%rax, %xmm9
	vpbroadcastq	%xmm9, %ymm9
	vpminsq	%ymm9, %ymm3, %ymm3

	# Load sorted[mid] for each lane
	vpermq	$0x00, %ymm3, %ymm5
	vmovq	%ymm5, %rax
	mov	(%r12, %rax, 8), %r11
	mov	%r11, (%rsp)

	vpermq	$0x11, %ymm3, %ymm5
	vmovq	%ymm5, %rax
	mov	(%r12, %rax, 8), %r11
	mov	%r11, 8(%rsp)

	vpermq	$0x22, %ymm3, %ymm5
	vmovq	%ymm5, %rax
	mov	(%r12, %rax, 8), %r11
	mov	%r11, 16(%rsp)

	vpermq	$0x33, %ymm3, %ymm5
	vmovq	%ymm5, %rax
	mov	(%r12, %rax, 8), %r11
	mov	%r11, 24(%rsp)

	vmovdqu	(%rsp), %ymm4

	# key_gt = (key > gathered)
	vpcmpgtq	%ymm4, %ymm0, %ymm5

	# xor_mask = lo ^ hi  (zero iff converged)
	vpxor	%ymm1, %ymm2, %ymm6

	# update_mask = (lo^hi) & key_gt
	vpand	%ymm6, %ymm5, %ymm5

	# lo = (update_mask & (mid+1)) | (~update_mask & lo)
	vpaddq	%ymm8, %ymm3, %ymm7
	vpand	%ymm5, %ymm7, %ymm6
	vpandn	%ymm5, %ymm1, %ymm1
	vpor	%ymm6, %ymm1, %ymm1

	# Store results
	vmovdqu	%ymm1, (%r8, %r9, 8)

	add	$4, %r9
	jmp	.Louter

	# ===== Tail: scalar binary search for 1-3 remaining queries =====
.Ltail:
	mov	(%r13, %r9, 8), %rax		# rax = key
	xor	%rcx, %rcx			# rcx = lo = 0
	mov	%r15, %rdx			# rdx = hi = n

.Lscalar:
	cmp	%rcx, %rdx
	jge	.Lscalar_done
	lea	(%rcx, %rdx), %r11		# r11 = lo + hi
	shr	$1, %r11			# r11 = mid
	cmp	(%r12, %r11, 8), %rax	# key - sorted[mid]
	jge	.Lscalar_lo			# key >= sorted[mid] -> lo = mid+1
	mov	%r11, %rdx			# hi = mid
	jmp	.Lscalar
.Lscalar_lo:
	lea	1(%r11), %rcx		# lo = mid + 1
	jmp	.Lscalar
.Lscalar_done:
	mov	%rcx, (%r8, %r9, 8)		# idx[t] = lo
	inc	%r9
	jmp	.Louter

.Lend:
	vzeroupper
	add	$32, %rsp
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	ret

	.size lower_bound, .-lower_bound
