# LU factorisation with partial pivoting, row-major double matrix.
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
# Returns 0, or k+1 for the first column k whose pivot column is entirely zero.
#
# Registers (callee-saved, pushed in prologue):
#   rbx = n, r15 = A, rbp = ipiv, r14 = info, r12 = k, r13 = p
#   r11 = row stride in bytes (n*8)
#   xmm7 = 0x7FFF...FFFF (absolute-value mask)

	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# n
	movq	%rsi, %r15		# A
	movq	%rdx, %rbp		# ipiv
	xorq	%r14, %r14		# info = 0
	movq	%rbx, %r11
	shlq	$3, %r11		# row stride in bytes
	pcmpeqd	%xmm7, %xmm7
	psrlq	$1, %xmm7		# abs mask
	xorq	%r12, %r12		# k = 0

kloop:
	cmpq	%rbx, %r12
	jge	kdone

	# rcx = &A[k][k]
	movq	%r12, %rax
	imulq	%rbx, %rax
	addq	%r12, %rax
	leaq	(%r15,%rax,8), %rcx

	# ---- pivot search: p = smallest i >= k maximising |A[i][k]| ----
	movq	%r12, %r13		# p = k
	movsd	(%rcx), %xmm1
	andpd	%xmm7, %xmm1		# best = |A[k][k]|
	movq	%r12, %r8
	incq	%r8			# i = k+1
	leaq	(%rcx,%r11), %r9	# &A[k+1][k]
piv:
	cmpq	%rbx, %r8
	jge	pivdone
	movsd	(%r9), %xmm2
	andpd	%xmm7, %xmm2
	ucomisd	%xmm1, %xmm2		# xmm2 > xmm1 ?
	jbe	pivnext			# strict '>' keeps the smallest index on ties
	movapd	%xmm2, %xmm1
	movq	%r8, %r13
pivnext:
	addq	%r11, %r9
	incq	%r8
	jmp	piv
pivdone:
	movq	%r13, (%rbp,%r12,8)	# ipiv[k] = p

	# ---- interchange rows k and p (entire rows) ----
	cmpq	%r12, %r13
	je	noswap
	movq	%r12, %rax
	imulq	%r11, %rax
	addq	%r15, %rax		# row k base
	movq	%r13, %rdx
	imulq	%r11, %rdx
	addq	%r15, %rdx		# row p base
	xorq	%rsi, %rsi
swl:
	cmpq	%r11, %rsi
	jge	noswap
	movq	(%rax,%rsi), %rcx
	movq	(%rdx,%rsi), %r8
	movq	%r8, (%rax,%rsi)
	movq	%rcx, (%rdx,%rsi)
	addq	$8, %rsi
	jmp	swl
noswap:

	# ---- zero pivot check (xmm1 still holds |pivot|) ----
	xorpd	%xmm5, %xmm5
	ucomisd	%xmm5, %xmm1
	jp	haspiv			# NaN: treat as nonzero
	je	zerop

haspiv:
	# rcx = &A[k][k], xmm1 = pivot (signed)
	movq	%r12, %rax
	imulq	%rbx, %rax
	addq	%r12, %rax
	leaq	(%r15,%rax,8), %rcx
	movsd	(%rcx), %xmm1

	# rdx = row k base, r10 = k*8, r9 = row k+1 base
	movq	%r12, %rdx
	imulq	%r11, %rdx
	addq	%r15, %rdx
	movq	%r12, %r10
	shlq	$3, %r10
	leaq	(%rdx,%r11), %r9
	movq	%r12, %r8
	incq	%r8			# i = k+1

rowloop:
	cmpq	%rbx, %r8
	jge	rowdone

	# l = A[i][k] / pivot ; store back
	movsd	(%r9,%r10), %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, (%r9,%r10)

	# A[i][j] -= l * A[k][j] for j = k+1 .. n-1
	leaq	8(%r10), %rsi
colloop:
	cmpq	%r11, %rsi
	jge	colsdone
	movsd	(%rdx,%rsi), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	(%r9,%rsi), %xmm4
	subsd	%xmm3, %xmm4
	movsd	%xmm4, (%r9,%rsi)
	addq	$8, %rsi
	jmp	colloop
colsdone:
	addq	%r11, %r9
	incq	%r8
	jmp	rowloop
rowdone:
	jmp	nextk

zerop:
	# pivot column is zero: nothing divided, no update
	testq	%r14, %r14
	jnz	nextk
	leaq	1(%r12), %r14		# info = k+1 for the first such k

nextk:
	incq	%r12
	jmp	kloop

kdone:
	movq	%r14, %rax

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lu, .-lu

	.section	.note.GNU-stack,"",@progbits
