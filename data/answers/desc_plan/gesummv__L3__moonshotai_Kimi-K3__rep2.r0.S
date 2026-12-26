# gesummv:  y[i] = alpha * sum_j(A[i][j]*x[j]) + beta * sum_j(B[i][j]*x[j])
#
# System V AMD64:
#   rdi = n (long, >= 1), xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Register use inside:
#   rdi = n (unchanged), r11 = n & ~7
#   rsi = pA (current row of A), rdx = pB (current row of B); both += 8*n per row
#   r10 = i (row index), rax = j (column index)
#   ymm2/ymm3 = dotA accumulators, ymm4/ymm5 = dotB accumulators
#   ymm6/ymm7 = load temporaries
# Only caller-saved registers are used; no frame, no calls.

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	movq	%rdi, %r11
	andq	$-8, %r11		# r11 = n8 = n & ~7 (vector-loop bound)
	xorl	%r10d, %r10d		# i = 0

.Louter:
	# --- start row i: clear accumulators, j = 0 ---
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	xorl	%eax, %eax		# j = 0
	cmpq	%r11, %rax
	jge	.Lmid			# skip main loop when n < 8

	# --- main loop: 8 columns per iteration ---
	.p2align 4
.Lvec8:
	vmovupd	(%r8,%rax,8), %ymm7	# x[j..j+3]
	vmovupd	(%rsi,%rax,8), %ymm6	# A[i][j..j+3]
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	(%rdx,%rax,8), %ymm6	# B[i][j..j+3]
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4

	vmovupd	32(%r8,%rax,8), %ymm7	# x[j+4..j+7]
	vmovupd	32(%rsi,%rax,8), %ymm6	# A[i][j+4..j+7]
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	vmovupd	32(%rdx,%rax,8), %ymm6	# B[i][j+4..j+7]
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5

	addq	$8, %rax
	cmpq	%r11, %rax
	jl	.Lvec8

.Lmid:
	# --- one 4-wide step if bit 2 of n is set (j == n8 here) ---
	testq	$4, %rdi
	je	.Lreduce
	vmovupd	(%r8,%rax,8), %ymm7
	vmovupd	(%rsi,%rax,8), %ymm6
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	(%rdx,%rax,8), %ymm6
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	addq	$4, %rax

.Lreduce:
	# --- horizontal reduction: dotA -> low lane of xmm2 ---
	vaddpd	%ymm3, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	# --- horizontal reduction: dotB -> low lane of xmm4 ---
	vaddpd	%ymm5, %ymm4, %ymm4
	vextractf128	$1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	# --- scalar tail: remaining (n & 3) columns ---
	cmpq	%rdi, %rax
	jge	.Lrowdone
	.p2align 4
.Ltail:
	vmovsd	(%rsi,%rax,8), %xmm6
	vmulsd	(%r8,%rax,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	(%rdx,%rax,8), %xmm6
	vmulsd	(%r8,%rax,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Ltail

.Lrowdone:
	# --- finish row: tmp[i] is scratch; y[i] = alpha*dotA + beta*dotB ---
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = dotA (contents unchecked)
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dotA
	vmulsd	%xmm1, %xmm4, %xmm4	# beta  * dotB
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)	# y[i]

	# --- advance row pointers by n*8 bytes, i++ ---
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx
	addq	$1, %r10
	cmpq	%rdi, %r10
	jl	.Louter

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
