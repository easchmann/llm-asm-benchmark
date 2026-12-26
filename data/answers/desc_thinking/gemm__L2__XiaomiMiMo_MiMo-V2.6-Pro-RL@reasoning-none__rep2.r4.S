# ============================================================================
# gemm – C = alpha * A * B + beta * C
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# All matrices stored row-major.
# AVX2 implementation with 4-column unrolling in j for better instruction-level
# parallelism along nk, then scalar tail for remaining columns.
# ============================================================================

	.text
	.globl	gemm
	.type	gemm, @function

gemm:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Prologue: move arguments to callee-saved registers
	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %r13		# r13 = nj
	movq	%rdx, %r14		# r14 = nk
	movq	%rcx, %r15		# r15 = C
	movq	%r8,  %rbp		# rbp = A (row pointer)
	# %r9 = B (base, never changes)

	# Save alpha and beta in vector registers (3-operand AVX form)
	vmovsd	%xmm0, %xmm0, %xmm12	# xmm12 = alpha
	vmovsd	%xmm1, %xmm1, %xmm13	# xmm13 = beta

	# Precompute byte strides
	#   C / B row stride = nj * 8  (stored in rbx)
	#   A row stride     = nk * 8  (stored in ??? – use stack? No – we use a
	#                                different approach: compute on-the-fly)
	movq	%r13, %rbx
	salq	$3, %rbx		# rbx = nj * 8

	# We also need nj*8 as we loop j in steps of 4 columns
	# r10 = j counter (bytes offset into C row)
	xorq	%r10, %r10		# r10 = 0 (byte offset into columns)

	# Outer loop: ni rows of A (and C)
	movq	%r12, %rdi		# rdi = i counter

.Li_loop:
	testq	%rdi, %rdi
	jz	.Ldone
	decq	%rdi

	# r15 = &C[i][0]
	# rbp = &A[i][0]
	# r9  = &B[0][0] (B base, unchanged)

	# j loop: process nj columns, 4 at a time
	xorq	%r10, %r10		# r10 = byte offset into columns

.Lj_loop_vector:
	movq	%r10, %rax
	addq	$32, %rax		# check if 4 more columns fit (32 bytes)
	cmpq	%rbx, %rax
	ja	.Lj_loop_scalar

	# --- Vectorised j-block: columns j = r10/8 .. r10/8+3 ---
	# acc0..acc3 = 0  (4 independent accumulators)
	vxorpd	%xmm4,  %xmm4,  %xmm4
	vxorpd	%xmm5,  %xmm5,  %xmm5
	vxorpd	%xmm6,  %xmm6,  %xmm6
	vxorpd	%xmm7,  %xmm7,  %xmm7

	# r11 = &B[0][j]
	leaq	(%r9,%r10), %r11
	# r12 = &A[i][0]  (reuse r12 = nk temporarily, but we need nk – save it)
	movq	%rbp, %rax		# rax = &A[i][k]
	xorq	%rcx, %rcx		# rcx = k

.Lk_loop_vec:
	cmpq	%r14, %rcx
	jge	.Lk_done_vec

	vmovsd	(%rax,%rcx,8), %xmm2	# xmm2 = A[i][k]
	vmovsd	%xmm2, %xmm2, %xmm3

	# acc0 += A[i][k] * B[k][j]
	vfmadd231sd (%r11), %xmm3, %xmm4
	# acc1 += A[i][k] * B[k][j+1]
	vfmadd231sd 8(%r11), %xmm3, %xmm5
	# acc2 += A[i][k] * B[k][j+2]
	vfmadd231sd 16(%r11), %xmm3, %xmm6
	# acc3 += A[i][k] * B[k][j+3]
	vfmadd231sd 24(%r11), %xmm3, %xmm7

	# advance to next row of B: + nj*8
	addq	%rbx, %r11
	incq	%rcx
	jmp	.Lk_loop_vec

.Lk_done_vec:
	# Compute C[i][j..j+3] = alpha*acc + beta*C[i][j..j+3]
	leaq	(%r15,%r10), %rax	# rax = &C[i][j]

	vmulsd	%xmm12, %xmm4, %xmm4
	vfmadd231sd (%rax), %xmm13, %xmm4
	vmovsd	%xmm4, (%rax)

	vmulsd	%xmm12, %xmm5, %xmm5
	vfmadd231sd 8(%rax), %xmm13, %xmm5
	vmovsd	%xmm5, 8(%rax)

	vmulsd	%xmm12, %xmm6, %xmm6
	vfmadd231sd 16(%rax), %xmm13, %xmm6
	vmovsd	%xmm6, 16(%rax)

	vmulsd	%xmm12, %xmm7, %xmm7
	vfmadd231sd 24(%rax), %xmm13, %xmm7
	vmovsd	%xmm7, 24(%rax)

	addq	$32, %r10
	jmp	.Lj_loop_vector

	# --- Scalar tail for remaining columns ---
.Lj_loop_scalar:
	cmpq	%rbx, %r10
	jae	.Lj_done

	# j = r10/8
	# acc = 0
	vxorpd	%xmm4, %xmm4, %xmm4

	# r11 = &B[0][j]
	leaq	(%r9,%r10), %r11
	movq	%rbp, %rax		# rax = &A[i][0]
	xorq	%rcx, %rcx

.Lk_loop_scalar:
	cmpq	%r14, %rcx
	jge	.Lk_done_scalar

	vmovsd	(%rax,%rcx,8), %xmm2
	vfmadd231sd (%r11), %xmm2, %xmm4
	addq	%rbx, %r11
	incq	%rcx
	jmp	.Lk_loop_scalar

.Lk_done_scalar:
	leaq	(%r15,%r10), %rax
	vmulsd	%xmm12, %xmm4, %xmm4
	vfmadd231sd (%rax), %xmm13, %xmm4
	vmovsd	%xmm4, (%rax)

	addq	$8, %r10
	jmp	.Lj_loop_scalar

.Lj_done:
	# Advance C row pointer and A row pointer
	addq	%rbx, %r15		# C row ptr += nj*8
	movq	%r14, %rax
	salq	$3, %rax
	addq	%rax, %rbp		# A row ptr += nk*8
	jmp	.Li_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
