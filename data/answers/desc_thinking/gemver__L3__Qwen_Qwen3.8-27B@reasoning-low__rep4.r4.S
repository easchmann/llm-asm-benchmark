	.file	"gemver.s"
	.text
	.globl	gemver
	.type	gemver, @function
	.size	gemver, .-gemver
	.section .note.GNU-stack, "", @progbits

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# System V ABI argument mapping:
	#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	#   xmm0 = alpha, xmm1 = beta
	#   stack: [rbp+16]=w, [rbp+24]=x, [rbp+32]=y, [rbp+40]=z

	movq	16(%rbp), %r12		# r12 = w
	movq	24(%rbp), %r13		# r13 = x
	movq	32(%rbp), %r14		# r14 = y
	movq	40(%rbp), %r15		# r15 = z
	movq	%rdi, %rbx			# rbx = n

	# ===== STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] =====
	movq	$0, %rax
.Ls1_i:
	cmpq	%rbx, %rax
	jge	.Ls1_done

	movsd	(%rdx,%rax,8), %xmm2		# u1[i]
	movsd	(%r8,%rax,8), %xmm3		# u2[i]

	# r10 = &A[i*n]
	movq	%rax, %r10
	imulq	%rbx, %r10
	shlq	$3, %r10
	leaq	(%rsi,%r10), %r10

	movq	$0, %r11
.Ls1_j:
	cmpq	%rbx, %r11
	jge	.Ls1_i_next

	movsd	(%rcx,%r11,8), %xmm4		# v1[j]
	mulsd	%xmm2, %xmm4			# u1[i]*v1[j]
	movsd	(%r9,%r11,8), %xmm5		# v2[j]
	mulsd	%xmm3, %xmm5			# u2[i]*v2[j]
	addsd	%xmm5, %xmm4			# sum of outer products
	addsd	(%r10,%r11,8), %xmm4		# + A[i][j]
	movsd	%xmm4, (%r10,%r11,8)		# store

	incl	%r11d
	jmp	.Ls1_j

.Ls1_i_next:
	incl	%eax
	jmp	.Ls1_i
.Ls1_done:

	# ===== STEP 2: x[i] += beta * (A^T * y)[i] + z[i] =====
	movq	$0, %rax
.Ls2_i:
	cmpq	%rbx, %rax
	jge	.Ls2_done

	xorpd	%xmm4, %xmm4
	movq	$0, %r11
.Ls2_j:
	cmpq	%rbx, %r11
	jge	.Ls2_j_done

	# A[j][i] is at offset (j*n + i) * 8
	movq	%r11, %r10
	imulq	%rbx, %r10
	addq	%rax, %r10
	shlq	$3, %r10

	movsd	(%rsi,%r10), %xmm5
	mulsd	(%r14,%r11,8), %xmm5		# A[j][i] * y[j]
	addsd	%xmm5, %xmm4			# accumulate

	incl	%r11d
	jmp	.Ls2_j

.Ls2_j_done:
	mulsd	%xmm1, %xmm4			# * beta
	addsd	(%r15,%rax,8), %xmm4		# + z[i]
	movsd	(%r13,%rax,8), %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, (%r13,%rax,8)		# x[i] += result

	incl	%eax
	jmp	.Ls2_i
.Ls2_done:

	# ===== STEP 3: w[i] += alpha * (A * x)[i] =====
	movq	$0, %rax
.Ls3_i:
	cmpq	%rbx, %rax
	jge	.Ls3_done

	xorpd	%xmm4, %xmm4

	# r10 = &A[i*n]
	movq	%rax, %r10
	imulq	%rbx, %r10
	shlq	$3, %r10
	leaq	(%rsi,%r10), %r10

	movq	$0, %r11
.Ls3_j:
	cmpq	%rbx, %r11
	jge	.Ls3_j_done

	movsd	(%r10,%r11,8), %xmm5
	mulsd	(%r13,%r11,8), %xmm5		# A[i][j] * x[j]
	addsd	%xmm5, %xmm4			# accumulate

	incl	%r11d
	jmp	.Ls3_j

.Ls3_j_done:
	mulsd	%xmm0, %xmm4			# * alpha
	movsd	(%r12,%rax,8), %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, (%r12,%rax,8)		# w[i] += result

	incl	%eax
	jmp	.Ls3_i
.Ls3_done:

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
