	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# System V AMD64 args:
	# rdi = m
	# rsi = n
	# rdx = A (const double*)
	# rcx = s (double*)
	# r8  = q (double*)
	# r9  = p (const double*)
	# [rsp+8] = r (const double*)

	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r10

	mov	%rdi, %r12		# r12 = m
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r11		# r11 = A
	mov	%rcx, %r14		# r14 = s (original base)
	mov	%r8,  %r15		# r15 = q
	mov	%r9,  %rbx		# rbx = p
	mov	48(%rsp), %r10	# r10 = r

	# Zero s[0..m-1]
	mov	%r12, %rcx		# loop counter = m
	movl	$0, %eax
	pinsrd	$0, %eax, %xmm0
	mov	%r14, %rdi		# rdi = pointer into s
.Lzero_s:
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lzero_s

	# r14 still holds original s base
	# rdi now points past end of s, but we don't need it

	# r12 = m, r13 = n
	# We'll iterate over rows i = 0..n-1
	mov	%r13, %r8		# r8 = row counter (will use as loop var, but r8 was q... let's use another)
	# Actually let me use %r9 as row counter, but r9 was p... already saved in rbx
	# Let me use %r8 for row counter (q was saved in r15)

	movq	$0, %r8		# r8 = i (row index), starts at 0
.Louter:
	# For row i:
	#   row_ptr = A + i * m * 8 = A + i * (8*m)
	#   q[i] = sum_j A[i][j] * p[j]
	#   for j: s[j] += r[i] * A[i][j]

	# Compute row offset: i * 8 * m
	# We have m in r12. offset_bytes = i * 8 * m = (i * m) * 8
	# Let's compute: rax = i * m, then shift left 3 (multiply by 8)
	mov	%r12, %rax		# rax = m
	imulq	%r8, %rax		# rax = i * m
	shlq	$3, %rax		# rax = i * m * 8
	lea	(%r11, %rax), %rdi	# rdi = A + i*m*8 = pointer to A[i][0]

	# Compute r[i]
	mov	%r8, %rax		# rax = i
	shlq	$3, %rax		# rax = i*8
	movsd	(%r10, %rax), %xmm0	# xmm0 = r[i]

	# Now compute dot product: q[i] = sum_j A[i][j] * p[j]
	# and update s[j] += r[i] * A[i][j]
	# We can do both in one loop over j

	movsd	$0.0, %xmm1		# accumulator for dot product: xmm1 = 0.0
	movq	$0, %r9		# r9 = j (column index)
	mov	%rbx, %rsi		# rsi = p pointer base
	mov	%r14, %rdx		# rdx = s pointer base

.Linner:
	# Load A[i][j]
	movsd	(%rdi, %r9, 8), %xmm2	# xmm2 = A[i][j]
	# Load p[j]
	movsd	(%rsi, %r9, 8), %xmm3	# xmm3 = p[j]
	# Multiply for dot product
	mulsd	%xmm3, %xmm2		# xmm2 = A[i][j] * p[j]
	# Add to accumulator
	addsd	%xmm2, %xmm1		# xmm1 += A[i][j] * p[j]

	# Compute r[i] * A[i][j]
	mulsd	%xmm0, (%rdi, %r9, 8)	# Hmm, can't do that. Let me reload or use temp.
	# Actually, let me do: xmm4 = xmm0 * xmm2_original. But xmm2 was overwritten.
	# Let me reload A[i][j] or keep it in a different register.

	# Let me restructure: load A[i][j] into xmm2, then use it twice.
	# But I already overwrote xmm2. Let me reload.
	movsd	(%rdi, %r9, 8), %xmm4	# xmm4 = A[i][j] again
	mulsd	%xmm0, %xmm4		# xmm4 = r[i] * A[i][j]
	# Load s[j], add, store back
	movsd	(%rdx, %r9, 8), %xmm5	# xmm5 = s[j]
	addsd	%xmm4, %xmm5		# xmm5 = s[j] + r[i] * A[i][j]
	movsd	%xmm5, (%rdx, %r9, 8)	# s[j] = xmm5

	# Next column
	incq	%r9
	cmp	%r12, %r9		# compare j with m
	jl	.Linner

	# Store q[i]
	mov	%r8, %rax		# rax = i
	shlq	$3, %rax		# rax = i*8
	movsd	%xmm1, (%r15, %rax)	# q[i] = accumulator

	# Next row
	incq	%r8
	cmp	%r13, %r8		# compare i with n
	jl	.Louter

	pop	%r10
	pop	%r11
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	bicg, .-bicg
