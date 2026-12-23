# ============================================================================
# gemm – C = alpha * A * B + beta * C
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Matrices are row-major.  All sizes ≥ 1.  No aliasing.
# ============================================================================

	.text
	.globl	gemm
	.type	gemm, @function

gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ---- constants -------------------------------------------------------
	leaq	(,%rdx,8), %rbx		# rbx = nk*8  (A row byte stride)
	leaq	(,%rsi,8), %rbp		# rbp = nj*8  (B row and C row byte stride)

	# ---- outer i loop (rows of C) ---------------------------------------
	# r12 = C current row pointer
	# r13 = A current row pointer
	# r14 = B base pointer
	# r15 = remaining i count
	movq	%rcx, %r12		# C row ptr
	movq	%r8,  %r13		# A row ptr
	movq	%r9,  %r14		# B base (constant)
	movq	%rdi, %r15		# i counter

	# Broadcast alpha and beta into XMM registers we can reuse
	vmovsd	%xmm0, %xmm12		# xmm12 = alpha
	vmovsd	%xmm1, %xmm13		# xmm13 = beta

.Louter:
	testq	%r15, %r15
	jz	.Ldone
	decq	%r15

	# ---- inner j loop (columns of C) ------------------------------------
	# r8 = C ptr (current cell)
	# r9 = B ptr (current cell in row 0 of B for column j)
	movq	%r12, %r8		# C[i][0]
	movq	%r14, %r9		# B[0][0]
	xorl	%r10d, %r10d		# j counter

	jmp	.Lj_check
.Lj_body:
	# ---- compute C[i][j] ---------------------------------------------
	#   acc = sum_k A[i][k] * B[k][j]
	vxorpd	%xmm4, %xmm4, %xmm4

	movq	%r13, %rsi		# rsi = &A[i][0]  (walks forward)
	movq	%r9,  %rdi		# rdi = &B[0][j]  (walks forward)
	xorl	%ecx, %ecx		# k counter

	jmp	.Lk_check
.Lk_body:
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdi), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4

	addq	$8, %rsi		# A[i][k+1]
	addq	%rbp, %rdi		# B[k+1][j]

	incl	%ecx
.Lk_check:
	# rdx = nk (still holds nk from entry)
	cmpq	%rdx, %rcx
	jl	.Lk_body

	#   result = beta * C[i][j] + alpha * acc
	vmovsd	(%r8),  %xmm3
	vmulsd	%xmm13, %xmm3, %xmm3	# beta * C
	vmulsd	%xmm12, %xmm4, %xmm4	# alpha * acc
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8)

	addq	$8, %r8			# C[i][j+1]
	addq	$8, %r9			# B[0][j+1]

	incl	%r10d
.Lj_check:
	# rsi = nj (still holds nj from entry)
	cmpq	%rsi, %r10
	jl	.Lj_body

	# advance row pointers
	addq	%rbp, %r12		# C row += nj*8
	addq	%rbx, %r13		# A row += nk*8

	jmp	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
