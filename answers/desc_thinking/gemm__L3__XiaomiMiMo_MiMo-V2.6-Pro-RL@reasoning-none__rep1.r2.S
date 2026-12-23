	.text
	.globl	gemm
	.p2align	4, 0x90
	.type	gemm, @function

# ============================================================================
# gemm(ni, nj, nk, alpha, beta, C, A, B)
#   Computes C := alpha*A*B + beta*C
#   A: ni x nk (row-major), B: nk x nj (row-major), C: ni x nj (row-major)
#
# Register usage:
#   %edi  = i        (row counter for A/C)
#   %esi  = j        (col counter for B/C)
#   %edx  = k        (inner counter)
#
#   %r8   = &C[i,0]  (pointer into current row of C)
#   %r9   = &B[0,j]  (pointer into current col of B)
#
#   %r14 = nj, %r15 = nk      (persistent dims)
#   %r13 = C, %r12 = A, %r11 = B  (persistent base pointers)
#   %rbx = &A[i,0]   (pointer into current row of A)
#   %rbp = k * nj    (row stride for B)
#
#   %xmm0 = alpha, %xmm1 = beta
#   %xmm4 = accumulator for C[i,j]
# ============================================================================

gemm:
	# Preserve callee-saved registers.
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Move all arguments into callee-saved registers.
	movq	%rdi, %r10	# r10 = ni
	movq	%rsi, %r14	# r14 = nj
	movq	%rdx, %r15	# r15 = nk
	movq	%rcx, %r13	# r13 = C
	movq	%r8,  %r12	# r12 = A
	movq	%r9,  %r11	# r11 = B

	# Outer loop over i (rows of A/C).
	xorl	%edi, %edi
.Li_start:
	cmpl	%r10d, %edi
	jae	.Li_done

	# Pointer to current row of A.
	movl	%edi, %eax
	imull	%r15d, %eax
	leaq	(%r12, %rax, 8), %rbx	# rbx = &A[i,0]

	# Pointer to current row of C.
	movl	%edi, %eax
	imull	%r14d, %eax
	leaq	(%r13, %rax, 8), %r8	# r8 = &C[i,0]

	# Middle loop over j (cols of B/C).
	xorl	%esi, %esi
.Lj_start:
	cmpl	%r14d, %esi
	jae	.Lj_done

	# Pointer to current column of B.
	leaq	(%r11, %rsi, 8), %r9	# r9 = &B[0,j]

	# acc = beta * C[i,j]
	movsd	(%r8, %rsi, 8), %xmm4
	mulsd	%xmm1, %xmm4

	# Inner loop over k.
	xorl	%edx, %edx
.Lk_loop:
	cmpl	%r15d, %edx
	jae	.Lk_done

	# Pointer into column of B: B + (k*nj + j)*8
	movl	%edx, %eax
	imull	%r14d, %eax
	addl	%esi, %eax
	movsd	(%r11, %rax, 8), %xmm5	# xmm5 = B[k,j]

	mulsd	(%rbx, %rdx, 8), %xmm5	# xmm5 *= A[i,k]
	addsd	%xmm5, %xmm4

	incl	%edx
	jmp	.Lk_loop

.Lk_done:
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, (%r8, %rsi, 8)

	incl	%esi
	jmp	.Lj_start

.Lj_done:
	incl	%edi
	jmp	.Li_start

.Li_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	retq

	.section	.note.GNU-stack,"",@progbits
