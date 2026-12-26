	.globl	gemm
	.text
	.type	gemm, @function
	.p2align	4
gemm:
	.cfi_startproc
	# args: <ni><nj><nk><alpha><beta><C><A><B>
	movq	%rdi, %r8			# r8 = ni
	movq	%rsi, %r9			# r9 = nj
	movq	%rdx, %r10			# r10 = nk
	movsd	%xmm0, %xmm15		# xmm15 = alpha

	# reload stack args
	# rsp+8  = C
	# rsp+16 = A
	# rsp+24 = B

	# lda = nk
	# ldb = nj
	# ldc = nj
	# leaq (nr = r9)

	# early exit conditions handled by loops
	testq	%r8, %r8
	jle	.L_done_idx
	testq	%r9, %r9
	jle	.L_done_idx

	movq	24(%rsp), %r11		# r11 = B
	movq	16(%rsp), %r12		# r12 = A
	movq	8(%rsp),  %r13		# r13 = C

	movsd	%xmm1, %xmm14		# xmm14 = beta

	# rax = j loop base? We'll use regs for j? Let us use:
	# r14 = i outer loop index
	# We don't need callee-saved as long as we don't push/pop.

	# We will use rax, rcx, rdx, rsi, rdi, rbp(careful) as scratch.
	# Avoid rbp or save it. Let's avoid rbp entirely.

	# Compute 8*nj -> rbx? rbx is callee-saved. Avoid. Use r8/r9?
	# Let's map:
	# r8 = ni
	# r9 = nj
	# r10 = nk
	# r11 = B base
	# r12 = A base
	# r13 = C base
	# r14 = i runner
	# r15 = j runner? But we need j while iterating k. Hmm.

	# Let us use stack sparingly to store row pointers. We'll allocate a small
	# local area by subtracting from rsp and then add it back at the end.

	subq	$64, %rsp		# allocate local stack
	# layout (rsp offsets):
	# 0  : Arow (updated)
	# 8  : Crow (updated)
	# 16 : j counter
	# 24 : 8 * nk (used for A row stride)
	# 32 : 8 * nj (used for C row stride and B col stride)
	# 40 : nk
	# 48 : nj
	# 56 : ni

	leaq	(%r10,%r10,2), %rax	# 3*nk
	addq	%r10, %rax		# 4*nk
	leaq	(%rax,%rax), %rax	# 8*nk
	movq	%rax, 24(%rsp)

	leaq	(%r9,%r9,2), %rax	# 3*nj
	addq	%r9, %rax		# 4*nj
	leaq	(%rax,%rax), %rax	# 8*nj
	movq	%rax, 32(%rsp)

	movq	%r10, 40(%rsp)		# nk
	movq	%r9, 48(%rsp)		# nj
	movq	%r8, 56(%rsp)		# ni

	# i loop counter
	xorq	%rax, %rax		# rax = i
.L_i_loop:
	cmpq	56(%rsp), %rax
	jge	.L_done

	# Arow = A + i * 8*nk
	movq	24(%rsp), %rcx
	imulq	%rax, %rcx		# i * 8*nk
	leaq	(%r12,%rcx), %rdi
	movq	%rdi, 0(%rsp)		# Arow

	# Crow = C + i * 8*nj
	movq	32(%rsp), %rcx
	imulq	%rax, %rcx		# i * 8*nj
	leaq	(%r13,%rcx), %rdi
	movq	%rdi, 8(%rsp)		# Crow

	# j loop counter in rsi
	xorq	%rsi, %rsi
.L_j_loop:
	cmpq	48(%rsp), %rsi
	jge	.L_i_next

	# acc = 0
	xorpd	%xmm0, %xmm0

	# Set up pointers for k loop
	movq	0(%rsp), %rdi		# Arow
	leaq	(%r11,%rsi,8), %rdx	# Bptr for column j (element at index [rdx + k*8*nj])
	movq	32(%rsp), %rcx		# 8*nj
	movq	40(%rsp), %r8		# nk
	xorq	%r9, %r9		# k (will increment each step)
	# We increment rdi by 8 each iter and rdx by rcx each iter.

	testq	%r8, %r8
	jle	.L_k_end
.L_k_loop:
	movsd	(%rdi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm0

	addq	$8, %rdi
	addq	%rcx, %rdx

	subq	$1, %r8
	jnz	.L_k_loop
.L_k_end:

	# C[i,j] = alpha * acc + beta * C[i,j]
	mulsd	%xmm15, %xmm0		# alpha * acc
	movq	8(%rsp), %r9		# Crow
	movsd	(%r9,%rsi,8), %xmm2
	mulsd	%xmm14, %xmm2		# beta * C
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%r9,%rsi,8)

	addq	$1, %rsi
	jmp	.L_j_loop

.L_i_next:
	# advance rax, which is i; we still need rax? no
	addq	$1, %rax
	jmp	.L_i_loop

.L_done:
	addq	$64, %rsp

.L_done_idx:
	ret
	.cfi_endproc
	.size	gemm, .-gemm
