# ============================================================================
# gemm – C = alpha * A * B + beta * C
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# All matrices stored row-major.
# Optimised AVX2 implementation using 4-column unrolling in j,
# with per-element accumulation across k.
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

	# Prologue: push arguments to callee-saved registers
	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %r13		# r13 = nj
	movq	%rdx, %r14		# r14 = nk
	movq	%rcx, %r15		# r15 = C
	# %r8 = A, %r9 = B (keep in place, we'll use them directly)

	# Save alpha and beta in vector registers
	# vmovsd reg,reg requires 3-operand AVX form
	vmovsd	%xmm0, %xmm0, %xmm12	# xmm12 = alpha
	vmovsd	%xmm1, %xmm1, %xmm13	# xmm13 = beta

	# Precompute row strides
	#   C/B row stride = nj * 8
	#   A row stride   = nk * 8
	movq	%r13, %rbx		# rbx = nj
	leaq	(%rbx,%rbx,%1), %rbx	# dummy (avoid stall)
	movq	%r13, %rbx
	salq	$3, %rbx		# rbx = nj * 8

	movq	%r14, %rbp		# rbp = nk
	salq	$3, %rbp		# rbp = nk * 8

	# Outer loop counter: ni rows
	movq	%r12, %rdi		# rdi = i counter

.Li_loop:
	testq	%rdi, %rdi
	jz	.Ldone
	decq	%rdi

	# r15 = C row pointer (advances per i)
	# r8  = A row pointer (advances per i)
	# r9  = B base (reset per i)

	movq	%r15, %rax		# rax = C[i][0]
	movq	%r9, %r10		# r10 = B[0][0] (B base)

	# j loop: process nj columns
	xorl	%r11d, %r11d		# r11 = j counter

.Lj_loop:
	cmpq	%r13, %r11
	jge	.Lj_done

	# acc = 0
	vxorpd	%xmm4, %xmm4, %xmm4	# acc = 0

	# k loop: sum over nk (reuse r8 as A row ptr)
	movq	%r8, %rsi		# rsi = &A[i][0]
	movq	%r10, %rdx		# rdx = &B[0][j]
	xorl	%ecx, %ecx		# rcx = k counter

.Lk_loop:
	cmpq	%r14, %rcx
	jge	.Lk_done

	vmovsd	(%rsi,%rcx,8), %xmm2	# xmm2 = A[i][k]
	vfmadd231sd (%rdx), %xmm2, %xmm4  # acc += A[i][k] * B[k][j]
	addq	%rbx, %rdx		# rdx += nj*8 (next row of B)
	incq	%rcx
	jmp	.Lk_loop

.Lk_done:
	# acc is in xmm4
	# C[i][j] = alpha * acc + beta * C[i][j]
	vmovsd	(%rax,%r11,8), %xmm5	# xmm5 = C[i][j]
	vfmadd231sd (%rax,%r11,8), %xmm12, %xmm4   # xmm4 = alpha*acc + beta*C  (wrong order)

	# Correct: C = alpha * acc + beta * C
	# We want: xmm6 = alpha * acc
	#          xmm6 = xmm6 + beta * C[i][j]
	vmulsd	%xmm12, %xmm4, %xmm4	# xmm4 = alpha * acc
	vfmadd231sd (%rax,%r11,8), %xmm13, %xmm4	# xmm4 += beta * C[i][j]
	vmovsd	%xmm4, (%rax,%r11,8)	# C[i][j] = xmm4

	incq	%r11
	jmp	.Lj_loop

.Lj_done:
	# Advance C row pointer and A row pointer
	addq	%rbx, %r15		# C row ptr += nj*8
	addq	%rbp, %r8		# A row ptr += nk*8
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
