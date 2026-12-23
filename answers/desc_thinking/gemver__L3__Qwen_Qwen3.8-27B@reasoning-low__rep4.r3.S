	.code64
	.globl gemver
	.text
	.type gemver, @function
	.section .note.GNU-stack, "", @progbits

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Args on entry:
	#   rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	#   [rbp+8]=w, [rbp+16]=x, [rbp+24]=y, [rbp+32]=z
	#   xmm0=alpha, xmm1=beta

	movq	8(%rbp), %r12		# r12 = w
	movq	16(%rbp), %r13		# r13 = x
	movq	24(%rbp), %r14		# r14 = y
	movq	32(%rbp), %r15		# r15 = z
	movq	%rdi, %rbx		# rbx = n

	# ===== STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] =====
	xorq	%rax, %rax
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

	xorq	%r11, %r11
.Ls1_j:
	cmpq	%rbx, %r11
	jge	.Ls1_i_next

	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movsd	(%rcx,%r11,8), %xmm4
	mulsd	%xmm2, %xmm4
	movsd	(%r9,%r11,8), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	addsd	(%r10,%r11,8), %xmm4
	movsd	%xmm4, (%r10,%r11,8)

	incl	%r11d
	jmp	.Ls1_j

.Ls1_i_next:
	incl	%eax
	jmp	.Ls1_i
.Ls1_done:

	# ===== STEP 2: x[i] += beta * (A^T * y)[i] + z[i] =====
	# (A^T * y)[i] = sum_j A[j][i] * y[j]
	xorq	%rax, %rax
.Ls2_i:
	cmpq	%rbx, %rax
	jge	.Ls2_done

	xorpd	%xmm4, %xmm4
	xorq	%r11, %r11
.Ls2_j:
	cmpq	%rbx, %r11
	jge	.Ls2_j_done

	# A[j][i] is at offset j*n + i
	movq	%r11, %r10
	imulq	%rbx, %r10
	addq	%rax, %r10
	shlq	$3, %r10

	movsd	(%rsi,%r10), %xmm5
	mulsd	(%r14,%r11,8), %xmm5
	addsd	%xmm5, %xmm4

	incl	%r11d
	jmp	.Ls2_j

.Ls2_j_done:
	mulsd	%xmm1, %xmm4		# * beta
	addsd	(%r15,%rax,8), %xmm4	# + z[i]
	# x[i] += xmm4
	movsd	(%r13,%rax,8), %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, (%r13,%rax,8)

	incl	%eax
	jmp	.Ls2_i
.Ls2_done:

	# ===== STEP 3: w[i] += alpha * (A * x)[i] =====
	# (A * x)[i] = sum_j A[i][j] * x[j]
	xorq	%rax, %rax
.Ls3_i:
	cmpq	%rbx, %rax
	jge	.Ls3_done

	xorpd	%xmm4, %xmm4
	movq	%rax, %r10
	imulq	%rbx, %r10
	shlq	$3, %r10
	leaq	(%rsi,%r10), %r10

	xorq	%r11, %r11
.Ls3_j:
	cmpq	%rbx, %r11
	jge	.Ls3_j_done

	movsd	(%r10,%r11,8), %xmm5
	mulsd	(%r13,%r11,8), %xmm5
	addsd	%xmm5, %xmm4

	incl	%r11d
	jmp	.Ls3_j

.Ls3_j_done:
	mulsd	%xmm0, %xmm4		# * alpha
	# w[i] += xmm4
	movsd	(%r12,%rax,8), %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, (%r12,%rax,8)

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

.size gemver, .-gemver
