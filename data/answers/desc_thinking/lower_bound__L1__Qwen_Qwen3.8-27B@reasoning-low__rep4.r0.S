	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Parameters (System V ABI, x86-64 Linux):
	# %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx

	# Save parameters to callee-saved registers
	mov	%rdi, %r15		# r15 = n
	mov	%rsi, %r12		# r12 = sorted
	mov	%rdx, %r14		# r14 = q
	mov	%rcx, %r13		# r13 = keys
	# %r8 = idx (caller-saved, safe since no function calls)

	# Compute max iterations = bsr(n) + 1
	mov	%r15, %rax
	bsr	%rax, %rax
	inc	%rax
	mov	%rax, %r10		# r10 = max iterations (>= 1 since n >= 1)

	# Precompute ymm6 = [1, 1, 1, 1]
	vmovq	$1, %xmm6
	vpmovqdq	%ymm6, %xmm6

	# Precompute ymm7 = [n-1, n-1, n-1, n-1]
	mov	%r15, %rax
	dec	%rax
	vmovq	%rax, %xmm7
	vpmovqdq	%ymm7, %xmm7

	xor	%r9, %r9		# r9 = t = 0

	.p2align 6
.Louter:
	cmp	%r14, %r9
	jge	.Lend

	# Check if at least 4 queries remain
	lea	(%r9, $4), %rax
	cmp	%r14, %rax
	jb	.Ltail

	# ===== Parallel binary search for 4 queries =====
	vmovdqu	%ymm0, (%r13, %r9, 8)	# ymm0 = keys[t..t+3]

	vpxor	%ymm1, %ymm1			# ymm1 = lo = [0,0,0,0]
	vmovq	%r15, %xmm2
	vpmovqdq	%ymm2, %xmm2			# ymm2 = hi = [n,n,n,n]

	mov	%r10, %rax			# iteration counter

.Linner:
	# mid = (lo + hi) >> 1
	vpaddq	%ymm3, %ymm1, %ymm2		# ymm3 = lo + hi
	vpsrlq	%ymm3, $1			# ymm3 = (lo + hi) >> 1
	vminsq	%ymm3, %ymm3, %ymm7		# ymm3 = min(mid, n-1) [clamp for safety]

	# Gather sorted[mid_i] for i=0..3
	vpgatherqq	%ymm4, (%r12)(%ymm3, 8)

	# k2[i] = 1 where key[i] > gathered[i] (i.e., gathered[i] < key[i])
	vpcmpgtq	%k2, %ymm0, %ymm4

	# hi[i] = mid[i] if gathered[i] >= key[i] (k2=0), else keep hi[i]
	vpblendmq	%ymm2, %ymm2, %ymm3, %k2

	# lo[i] = mid[i]+1 if gathered[i] < key[i] (k2=1), else keep lo[i]
	vpaddq	%ymm5, %ymm3, %ymm6		# ymm5 = mid + 1
	vpblendmq	%ymm1, %ymm5, %ymm1, %k2

	dec	%rax
	jnz	.Linner

	# Store results
	vmovdqu	(%r8, %r9, 8), %ymm1	# idx[t..t+3] = lo

	add	$4, %r9
	jmp	.Louter

	# ===== Tail: scalar binary search for 1-3 remaining queries =====
.Ltail:
	mov	(%r13, %r9, 8), %rax		# rax = key
	xor	%rcx, %rcx			# rcx = lo = 0
	mov	%r15, %rdx			# rdx = hi = n

.Lscalar:
	cmp	%rcx, %rdx			# compare hi - lo
	jle	.Lscalar_done
	lea	(%rcx, %rdx), %r11		# r11 = lo + hi
	shr	%r11, 1			# r11 = mid
	cmp	(%r12, %r11, 8), %rax	# sorted[mid] vs key
	jge	.Lscalar_hi
	lea	(%r11, $1), %rcx		# lo = mid + 1
	jmp	.Lscalar
.Lscalar_hi:
	mov	%r11, %rdx			# hi = mid
	jmp	.Lscalar
.Lscalar_done:
	mov	%rcx, (%r8, %r9, 8)		# idx[t] = lo
	inc	%r9
	jmp	.Louter

.Lend:
	vzeroupper
	ret

	.size lower_bound, .-lower_bound
