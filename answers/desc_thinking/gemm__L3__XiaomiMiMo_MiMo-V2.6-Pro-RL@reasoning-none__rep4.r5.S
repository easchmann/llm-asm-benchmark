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
	# Use rax as Bptr starting at B + j*8, add nj*8 each iter.
	leaq	(%r13,%r9,8), %rax	# rax = Bptr
	movq	%rdx, %rcx		# remaining k count
	movq	%rsi, %r10		# r10 = nj
.L_k_gen:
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
