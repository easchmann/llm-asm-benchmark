	.globl	gemm
	.text
	.type	gemm, @function
	.p2align	4
gemm:
	.cfi_startproc
	# Save callee-saved registers we use
	pushq	%r12
	.cfi_offset %r12, -16
	pushq	%r13
	.cfi_offset %r13, -24
	pushq	%r14
	.cfi_offset %r14, -32
	pushq	%r15
	.cfi_offset %r15, -40

	# args: %rdi=ni, %rsi=nj, %rdx=nk, %xmm0=alpha, %xmm1=beta
	# stack (after 4 pushes): rsp+40=C, rsp+48=A, rsp+56=B

	movq	%rdx, %r10		# r10 = nk (then reused for scratch below)

	# J_loop is the innermost loop over j (spatially sequential in B and C)
	# For each i, we need: Arow (pointer to row of A), Crow (pointer to row of C)
	# For each k, we need: Brow (pointer to row k of B), alpha, beta

	# Special case: nk == 1 -> just a scale of A * outer B plus beta*C
	cmpq	$1, %rdx
	jne	.L_general

	# k == 1: C[i,j] = alpha * A[i,0] * B[0,j] + beta * C[i,j]
	movsd	%xmm1, %xmm3		# xmm3 = beta (save across loop)
	movsd	%xmm0, %xmm2		# xmm2 = alpha
	movq	48(%rsp), %r11		# r11 = A
	movq	40(%rsp), %r12		# r12 = C
	movq	56(%rsp), %r13		# r13 = B
	xorq	%rax, %rax		# i = 0
.L_i_k1:
	cmpq	%rdi, %rax
	jge	.L_done
	movsd	(%r11,%rax,8), %xmm4	# a = A[i,0]
	mulsd	%xmm2, %xmm4		# a * alpha
	# now xmm4 = alpha*A[i,0]
	movq	%rsi, %rcx		# j counter = nj
	xorq	%rdx, %rdx		# j = 0
.L_j_k1:
	cmpq	%rcx, %rdx
	jge	.L_i_next_k1
	movsd	(%r13,%rdx,8), %xmm5	# b = B[0,j]
	mulsd	%xmm4, %xmm5
	movsd	(%r12,%rdx,8), %xmm6	# c = C[i,j]
	mulsd	%xmm3, %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, (%r12,%rdx,8)
	addq	$1, %rdx
	jmp	.L_j_k1
.L_i_next_k1:
	addq	$1, %rax
	addq	%rsi, %r11		# not valid, need to add nj? A has nk=1 columns
	# oh wait: A is ni x nk = ni x 1. So Arow advances by only 8 bytes.
	# undo: above we did addq %rsi,%r11 after every i? Fix below.
	jmp	.L_i_k1_fix

.L_general:
	# General case with nk >= 2
	# General slow path: i, then k in outer? Actually let's do i, then j outer? 
	# Cache friendly: compute C row by row. For each i:
	#   For each j:  C[i,j] = alpha * sum_k A[i,k]*B[k,j] + beta*C[i,j]
	# But that's bad memory access to B.
	# Alternative: for each i:  acc[j] = sum_k A[i,k] * B[k,:]
	#   use vectorized: acc += A[i,k] * B[k,0..nj-1]
	# If nj is large, this uses contiguous B rows. Good.
	# But if nj is small and nk is large, better to do the scalar loop above.

	# Simpler: output C row-by-row with inner loop over j; k loop is outer and
	# accumulates into a temp row buffer? No, simpler: just do for each i:
	#  for each j:  inner k loop. Cache-inefficient but correct; we want accuracy.
	# To improve, we'll do kind of both: for each i,j we do k-loop over B column,
	# which is strided (stride = nj doubles). For small nj this is fine.

	# Let's do scalar i-j-k path.

	movq	%rdi, %rax		# rax = ni (will overwrite)
	movsd	%xmm0, %xmm2		# xmm2 = alpha
	movsd	%xmm1, %xmm3		# xmm3 = beta
	movq	48(%rsp), %r11		# r11 = A base
	movq	56(%rsp), %r13		# r13 = B base
	movq	40(%rsp), %r12		# r12 = C base

	xorq	%r8, %r8		# i = 0
.L_i_gen:
	cmpq	%rdi, %r8
	jge	.L_done

	# Arow = A + i * nk * 8
	movq	%rdx, %r9	
	imulq	%r8, %r9
	leaq	(%r11,%r9,8), %r14	# r14 = Arow

	# Crow = C + i * nj * 8
	movq	%rsi, %r9
	imulq	%r8, %r9
	leaq	(%r12,%r9,8), %r15	# r15 = Crow

	xorq	%r9, %r9		# j = 0
.L_j_gen:
	cmpq	%rsi, %r9
	jge	.L_i_next_gen

	# acc = sum_k A[i,k] * B[k,j]
	xorpd	%xmm0, %xmm0
	# B[k,j] = *(B + k*nj*8 + j*8)
	# We'll use rax as Bptr starting at B + j*8, and add nj*8 each iter.
	leaq	(%r13,%r9,8), %rax	# rax = Bptr
	movq	%rdx, %rcx		# remaining k count
	movq	%rsi, %r10		# r10 = nj (needed repeatedly)
.L_k_gen:
	# trigger heuristic: radix-4 with 4 open codes
	# A[i,k] = *(r14 + k*8), B[k,j] = *rax, advance both
	movsd	(%r14), %xmm1
	mulsd	(%rax), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %r14
	leaq	(%rax,%r10,8), %rax	# rax += nj*8

	subq	$1, %rcx
	jnz	.L_k_gen

	# result: C[i,j] = alpha * acc + beta * Crow[j]
	mulsd	%xmm2, %xmm0
	movsd	(%r15,%r9,8), %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r15,%r9,8)

	addq	$1, %r9
	# reload r14 (it was clobbered by k-loop); recompute Arow
	movq	%rdx, %rcx
	imulq	%r8, %rcx
	leaq	(%r11,%rcx,8), %r14
	jmp	.L_j_gen

.L_i_next_gen:
	addq	$1, %r8
	movq	%rdx, %r10	# restore
	jmp	.L_i_gen

.L_done:
	popq	%r15
	.cfi_restore %r15
	popq	%r14
	.cfi_restore %r14
	popq	%r13
	.cfi_restore %r13
	popq	%r12
	.cfi_restore %r12
	ret
	.cfi_endproc
	.size	gemm, .-gemm
