	.section .note.GNU-stack, "", @progbits

	.text
	.globl trmm
	.type trmm, @function
trmm:
	# Save callee-saved registers we use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# System V calling convention:
	#   rdi = m
	#   rsi = n
	#   xmm0 = alpha
	#   rcx = A (m x m row-major, unit lower triangular)
	#   r8  = B (m x n row-major, in/out)
	#
	# Compute B = alpha * A^T * B
	#
	# A is unit lower triangular: diagonal conceptually 1, only strictly
	# lower entries A(k,i) for k > i are used.
	# A^T is unit upper triangular, so:
	#   C(i,j) = sum_k A^T(i,k) * B(k,j)
	#          = sum_k A(k,i) * B(k,j)
	#          = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j)
	#
	# So for each row i of B (processed top-to-bottom):
	#   B(i,:) = alpha * (B(i,:) + sum_{k=i+1}^{m-1} A(k,i) * B(k,:))
	#
	# Rows k > i are still original when we process row i, so this is
	# correct in-place.

	movq %rdi, %r12		# r12 = m
	movq %rsi, %r13		# r13 = n
	movq %rcx, %r14		# r14 = A
	movq %r8, %r15		# r15 = B

	# Save scalar alpha on stack (we need it repeatedly)
	subq $16, %rsp
	movsd %xmm0, (%rsp)

	# Precompute vector alpha broadcast (ymm1 = alpha * (1,1,1,1))
	vbroadcastsd (%rsp), %ymm1

	xorq %rbx, %rbx		# i = 0

.Louter_i:
	cmpq %r12, %rbx
	jge .Ldone_i

	# Pointer to B row i:  row offset = i*n
	movq %rbx, %rax
	imulq %r13, %rax		# rax = i*n
	leaq (%r15, %rax, 8), %r9	# r9 = &B[i][0]

	# ---------------------------------------------------------------
	# Step 1: B(i,:) += sum_{k=i+1}^{m-1} A(k,i) * B(k,:)
	# ---------------------------------------------------------------
	leaq 1(%rbx), %r10		# k = i+1

.Linner_k:
	cmpq %r12, %r10
	jge .Lsum_done

	# Load A(k,i): offset = k*m + i
	movq %r10, %rax
	imulq %r12, %rax		# rax = k*m
	addq %rbx, %rax			# + i
	movsd (%r14, %rax, 8), %xmm2	# xmm2 = A(k,i)
	vbroadcastsd %xmm2, %ymm2	# ymm2 = A(k,i) * (1,1,1,1)

	# Row k pointer: &B[k][0]
	movq %r10, %rax
	imulq %r13, %rax
	leaq (%r15, %rax, 8), %rdx	# rdx = &B[k][0]

	# Accumulate: B(i,j) += A(k,i) * B(k,j) for j = 0..n-1
	movq %r13, %r8		# count = n
	movq %r9, %rcx		# ptr_i
.Lacc_j:
	cmpq $8, %r8
	jl .Lacc_tail
	vmovupd (%rcx), %ymm3
	vmovupd (%rdx), %ymm4
	vfmadd231pd %ymm4, %ymm2, %ymm3		# ymm3 += A(k,i)*ymm4
	vmovupd %ymm3, (%rcx)
	addq $64, %rcx
	addq $64, %rdx
	subq $8, %r8
	jmp .Lacc_j
.Lacc_tail:
	testq %r8, %r8
	jz .Lacc_done
	movsd (%rcx), %xmm3
	movsd (%rdx), %xmm4
	vfmadd231sd %xmm4, %xmm2, %xmm3
	movsd %xmm3, (%rcx)
	addq $8, %rcx
	addq $8, %rdx
	subq $1, %r8
	jmp .Lacc_tail
.Lacc_done:
	incq %r10
	jmp .Linner_k

.Lsum_done:
	# ---------------------------------------------------------------
	# Step 2: B(i,:) *= alpha
	# ---------------------------------------------------------------
	movq %r13, %r8
	movq %r9, %rcx
.Lscale_j:
	cmpq $8, %r8
	jl .Lscale_tail
	vmovupd (%rcx), %ymm3
	vmulpd %ymm1, %ymm3, %ymm3
	vmovupd %ymm3, (%rcx)
	addq $64, %rcx
	subq $8, %r8
	jmp .Lscale_j
.Lscale_tail:
	testq %r8, %r8
	jz .Lscale_done
	movsd (%rcx), %xmm3
	movsd (%rsp), %xmm2
	mulsd %xmm2, %xmm3
	movsd %xmm3, (%rcx)
	addq $8, %rcx
	subq $1, %r8
	jmp .Lscale_tail
.Lscale_done:

	incq %rbx
	jmp .Louter_i

.Ldone_i:
	vzeroupper
	addq $16, %rsp

	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx

	ret
	.size trmm, .-trmm
