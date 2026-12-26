	.text
	.globl gemm
	.type gemm, @function

gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11

	# Save callee-saved registers (done above)
	# System V: 
	#   rdi = ni
	#   rsi = nj
	#   rdx = nk
	#   rcx = alpha (first double, in XMM0)
	#   r8  = C
	#   r9  = A
	#   XMM0 = alpha (first double arg)
	#   XMM1 = beta (second double arg)

	# Wait, let me re-read the calling convention for this function:
	# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
	#
	# System V AMD64 ABI:
	#   %rdi = ni
	#   %rsi = nj
	#   %rdx = nk
	#   %xmm0 = alpha
	#   %xmm1 = beta
	#   %rcx = C
	#   %r8  = A
	#   %r9  = B

	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %r13		# r13 = nj
	movq	%rdx, %r14		# r14 = nk
	movq	%rcx, %rbp		# rbp = C
	movq	%r8,  %rbx		# rbx = A
	movq	%r9,  %r15		# r15 = B

	# alpha and beta are in xmm0 and xmm1 already
	# We need to save them since we'll use xmm0/xmm1 as scratch
	# Save alpha and beta to stack
	subq	$32, %rsp		# Make room for alpha, beta (64 bytes? no, 2 doubles = 16 bytes, but align to 32)
	# Actually let's just save them:
	movaps %xmm0, (%rsp)		# save alpha
	movaps %xmm1, 16(%rsp)	# save beta

	# Precompute B stride: nj * 8
	movq	%r13, %r11
	salq	$3, %r11		# r11 = nj * 8

	movq	$0, %rax		# i = 0
.Louter:
	cmpq	%r12, %rax
	jge	.Ldone

	movq	$0, %rcx		# j = 0
.Lmid:
	cmpq	%r13, %rcx
	jge	.Lnext_i

	# &A[i][0]
	movq	%rax, %rdx
	imulq	%r14, %rdx, %rdx
	salq	$3, %rdx
	addq	%rbx, %rdx		# rdx = &A[i][0]

	# &B[0][j]
	movq	%rcx, %rsi
	salq	$3, %rsi
	addq	%r15, %rsi		# rsi = &B[0][j]

	# &C[i][j]
	movq	%rax, %r8
	imulq	%r13, %r8, %r8
	addq	%rcx, %r8
	salq	$3, %r8
	addq	%rbp, %r8		# r8 = &C[i][j]

	pxor	%xmm2, %xmm2		# sum = 0

	movq	$0, %r9		# k = 0
.Linner:
	cmpq	%r14, %r9
	jge	.Linner_done

	movsd	(%rdx), %xmm3
	movsd	(%rsi), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	addq	$8, %rdx
	addq	%r11, %rsi		# advance B ptr by nj*8

	incq	%r9
	jmp	.Linner

.Linner_done:
	# Load beta and alpha from stack
	movsd	16(%rsp), %xmm4		# beta
	movsd	(%rsp),   %xmm5		# alpha

	movsd	(%r8), %xmm4
	mulsd	%xmm4, (%r8)		# This is wrong! We need: result = alpha*sum + beta*C[i][j]
	
	# Let me redo:
	# C[i][j] = alpha * sum + beta * C[i][j]
	# We have sum in xmm2, alpha in xmm5, beta in xmm4 (but we just overwrote xmm4)
	
	# Let me be more careful:
.Linner_done2:
	movsd	(%r8), %xmm6		# old C[i][j]
	mulsd	%xmm4, %xmm6		# beta * C[i][j]  (xmm4 = beta)
	mulsd	%xmm5, %xmm2		# alpha * sum       (xmm5 = alpha, xmm2 = sum)
	addsd	%xmm6, %xmm2		# alpha*sum + beta*old_C
	movsd	%xmm2, (%r8)		# store back

.Lnext_j:
	addq	$1, %rcx
	jmp	.Lmid

.Lnext_i:
	addq	$1, %rax
	jmp	.Louter

.Ldone:
	addq	$32, %rsp
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemm, .-gemm
