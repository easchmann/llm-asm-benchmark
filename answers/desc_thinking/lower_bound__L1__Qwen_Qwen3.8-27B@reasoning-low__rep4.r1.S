	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Parameters (System V ABI, x86-64 Linux):
	# %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx

	mov	%rdi, %r15		# r15 = n
	mov	%rsi, %r12		# r12 = sorted
	mov	%rdx, %r14		# r14 = q
	mov	%rcx, %r13		# r13 = keys
	# %r8 = idx

	# max iterations = bsr(n) + 1
	mov	%r15, %rax
	bsr	%rax, %rax
	inc	%rax
	mov	%rax, %r10		# r10 = max iterations (>= 1 since n >= 1)

	xor	%r9, %r9		# r9 = t = 0

	.p2align 6
.Louter:
	cmp	%r14, %r9
	jge	.Lend

	# Check if at least 4 queries remain
	lea	$4(%r9), %rax
	cmp	%r14, %rax
	jb	.Ltail

	# ===== Parallel binary search for 4 queries =====
	vmovdqu (%r13, %r9, 8), %ymm0	# ymm0 = keys[t..t+3]

	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = lo = [0,0,0,0]
	mov	%r15, %rax
	vmovq	%rax, %xmm2
	vpbroadcastq %xmm2, %ymm2		# ymm2 = hi = [n,n,n,n]

	mov	%r10, %rax		# iteration counter

.Linner:
	# mid = (lo + hi) >> 1
	vpaddq	%ymm1, %ymm2, %ymm3	# ymm3 = lo + hi
	vpsrlq	$1, %ymm3, %ymm3		# ymm3 = mid

	# Gather sorted[mid_i] for i=0..3
	vpgatherqq 8(%r12)(%ymm3), %ymm4

	# ymm5[i] = -1 (all bits set) if key[i] > gathered[i], else 0
	vpcmpgtq %ymm4, %ymm0, %ymm5

	# new_hi = (key > gathered) ? old_hi : mid
	#        = (mask & old_hi) | (~mask & mid)
	vpand	%ymm5, %ymm2, %ymm6	# ymm6 = mask & old_hi
	vpandn	%ymm5, %ymm3, %ymm7	# ymm7 = ~mask & mid
	vpor	%ymm6, %ymm7, %ymm2	# ymm2 = new_hi

	# new_lo = (key > gathered) ? (mid + 1) : old_lo
	#        = (mask & old_lo) | (~mask & (mid+1))
	vpaddq	$1, %ymm3, %ymm7		# ymm7 = mid + 1
	vpand	%ymm5, %ymm1, %ymm6	# ymm6 = mask & old_lo
	vpandn	%ymm5, %ymm7, %ymm7	# ymm7 = ~mask & (mid+1)
	vpor	%ymm6, %ymm7, %ymm1	# ymm1 = new_lo

	dec	%rax
	jnz	.Linner

	# Store results: idx[t..t+3] = lo
	vmovdqu %ymm1, (%r8, %r9, 8)

	add	$4, %r9
	jmp	.Louter

	# ===== Tail: scalar binary search for 1-3 remaining queries =====
.Ltail:
	mov	(%r13, %r9, 8), %rax		# rax = key
	xor	%rcx, %rcx			# rcx = lo = 0
	mov	%r15, %rdx			# rdx = hi = n

.Lscalar:
	cmp	%rcx, %rdx			# compare hi vs lo
	jle	.Lscalar_done
	lea	(%rcx, %rdx), %r11		# r11 = lo + hi
	shr	$1, %r11			# r11 = mid
	cmp	(%r12, %r11, 8), %rax	# key - sorted[mid]
	jge	.Lscalar_lo		# key >= sorted[mid] -> lo = mid + 1
	mov	%r11, %rdx			# hi = mid
	jmp	.Lscalar
.Lscalar_lo:
	lea	$1(%r11), %rcx		# lo = mid + 1
	jmp	.Lscalar
.Lscalar_done:
	mov	%rcx, (%r8, %r9, 8)		# idx[t] = lo
	inc	%r9
	jmp	.Louter

.Lend:
	vzeroupper
	ret

	.size lower_bound, .-lower_bound
