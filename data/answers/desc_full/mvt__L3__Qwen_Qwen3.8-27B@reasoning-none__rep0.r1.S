	.text
	.globl mvt
	.type mvt, @function

mvt:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r12		# r12 = x1
	movq	%rdx, %r13		# r13 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,	%rbx		# rbx  = y_2
	movq	%r9,	%r10		# r10  = A

	movq	$0, %rax		# rax = i

.Louter:
	cmpq	%r14, %rax
	jge	.Ldone

	# i = %rax, n = %r14
	# Compute i * n
	movq	%rax, %r11
	imulq	%r14, %r11		# r11 = i * n

	# ---- Compute x1[i] += A[i] . y_1 ----
	# Row pointer: A + i*n
	leaq	(%r10,%r11,1), %r11	# r11 = &A[i*n]

	xorpd	%xmm0, %xmm0		# acc for x1 part = 0
	xorpd	%xmm1, %xmm1		# acc for x2 part = 0

	movq	$0, %rcx		# j = 0..n-1
	jmp	.Lx1_iter
.Lx1_iter:
	# xmm0 += A[r11 + j*8] * y1[j*8]
	movupd	%xmmword (%r11,%rcx,8), %xmm2
	mulpd	%xmmword (%r15,%rcx,8), %xmm2
	addpd	%xmm2, %xmm0

	incq	%rcx
	cmpq	%r14, %rcx
	jl	.Lx1_iter

	# Add to x1[i]
	movupd	%xmmword (%r12,%rax,8), %xmm2
	addpd	%xmm0, %xmm2
	movupd	%xmm2, %xmmword (%r12,%rax,8)

	# ---- Compute x2[i] += (A^T . y_2)[i] = sum_j A[j*n + i] * y2[j] ----
	# We need to iterate j from 0 to n-1, accessing A[j*n + i]
	# This is strided access. 
	xorpd	%xmm1, %xmm1		# acc for x2 part = 0
	movq	$0, %rcx		# j = 0
.Lx2_iter:
	# offset = j * n + i
	movq	%rcx, %r11
	imulq	%r14, %r11
	addq	%rax, %r11		# r11 = j*n + i
	movupd	%xmmword (%r10,%r11,8), %xmm2
	mulpd	%xmmword (%rbx,%rcx,8), %xmm2
	addpd	%xmm2, %xmm1

	incq	%rcx
	cmpq	%r14, %rcx
	jl	.Lx2_iter

	# Add to x2[i]
	movupd	%xmmword (%r13,%rax,8), %xmm2
	addpd	%xmm1, %xmm2
	movupd	%xmm2, %xmmword (%r13,%rax,8)

	incq	%rax
	jmp	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	movq	%rbp, %rsp
	popl	%rbp
	ret

	.size mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
