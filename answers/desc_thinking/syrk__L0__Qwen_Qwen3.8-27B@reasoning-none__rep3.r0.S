	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	# Arguments:
	# %rdi = n
	# %rsi = m
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rdx = C
	# %rcx = A

	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Align stack to 16 bytes (we've pushed 6 regs = 48 bytes, rsp was 16-aligned minus 8 for rbp = 8 mod 16)
	# Actually let's be careful. Let's just make sure we have enough space.
	# We'll use stack for temporary storage if needed.

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movsd	%xmm0, -8(%rbp)	# save alpha
	movsd	%xmm1, -16(%rbp)	# save beta
	movq	%rdx, %r14		# C
	movq	%rcx, %r15		# A

	# If n == 0, just return (though problem says n >= 1)
	cmpq	$0, %r12
	jle	.Ldone

	# Loop over i
	movq	$0, %r8		# i
.Li_loop:
	cmpq	%r12, %r8
	jge	.Ldone

	# For this i, first multiply C[i*n + 0..i] by beta
	# Then for each k in 0..m-1, add alpha * A[i*m+k] * A[j*m+k] for j in 0..i

	movsd	-8(%rbp), %xmm0	# load alpha
	movsd	-16(%rbp), %xmm1	# load beta

	# Phase 1: C[i*n + j] *= beta for j = 0..i
	# C[i*n + j] is at C + i*n*8 + j*8
	movq	%r8, %rax
	mulq	%r12, %rax		# rax = i * n
	movq	%r14, %rbx		# rbx = C
	shlq	$3, %rax		# rax = i * n * 8 (byte offset)
	addq	%rbx, %rax		# rax = &C[i*n]

	movq	%r8, %r9		# r9 = j, will go from 0 to i
	movq	$0, %r9
.Lbeta_loop:
	cmpq	%r8, %r9
	jg	.Lbeta_done

	# Multiply C[i*n + r9] by beta
	movq	%r9, %rax_tmp	# we'll just use direct indexing
	# C[i*n + r9] is at (%rax, %r9, 8)
	mulsd	%xmm1, (%rax, %r9, 8)

	incl	%r9
	jmp	.Lbeta_loop
.Lbeta_done:

	# Phase 2: for k = 0..m-1
	movq	$0, %r10		# k
.Lk_loop:
	cmpq	%r13, %r10
	jge	.Li_next

	# A[i*m + k] is at A + i*m + k
	# We need to compute A[i*m + k] once
	movq	%r8, %rax
	mulq	%r13, %rax		# rax = i * m
	addq	%r10, %rax		# rax = i * m + k
	movsd	(%r15, %rax, 8), %xmm2	# xmm2 = A[i*m + k]

	# Now for j = 0..i:
	# C[i*n + j] += alpha * A[i*m + k] * A[j*m + k]
	# = C[i*n + j] += alpha * xmm2 * A[j*m + k]
	
	movq	%r8, %r9		# j goes from 0 to i
	movq	$0, %r9
.Lj_loop:
	cmpq	%r8, %r9
	jg	.Lj_done

	# A[j*m + k] is at A + j*m + k
	movq	%r9, %rax
	mulq	%r13, %rax		# rax = j * m
	addq	%r10, %rax		# rax = j * m + k
	movsd	(%r15, %rax, 8), %xmm3	# xmm3 = A[j*m + k]

	# product = A[i*m+k] * A[j*m+k]
	mulsd	%xmm2, %xmm3	# xmm3 = A[i*m+k] * A[j*m+k]

	# product *= alpha
	mulsd	%xmm0, %xmm3	# xmm3 = alpha * A[i*m+k] * A[j*m+k]

	# C[i*n + j] += product
	# C[i*n + j] is at C + i*n + j, but we need to recompute since rax was overwritten
	# Actually, we can save the base of C[i*n] somewhere.
	# Let's recompute: C[i*n + j]
	# We have C in r14, i in r8, n in r12, j in r9
	movq	%r8, %rax
	mulq	%r12, %rax
	addq	%r9, %rax
	addsd	%xmm3, (%r14, %rax, 8)

	incl	%r9
	jmp	.Lj_loop
.Lj_done:

	incl	%r10
	jmp	.Lk_loop

.Li_next:
	incl	%r8
	jmp	.Li_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
