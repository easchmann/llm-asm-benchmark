	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Arguments:
	#   rdi = m                     (long)
	#   rsi = n                     (long)
	#   rdx = const double *A       (n x m, row-major)
	#   rcx = double *s             (m)
	#   r8  = double *q             (n)
	#   r9  = const double *p       (m)
	#   8(%rsp) = const double *r   (n)  (stack arg)

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# After 6 pushes, the stack arg lives at 8 + 6*8 = 56(%rsp)
	movq	56(%rsp), %r15		# r15 = r

	# Register allocation:
	#   rbx = m
	#   r11 = n
	#   r13 = A base
	#   r14 = s base
	#   r12 = q base
	#   r15 = r base
	#   r9  = p base
	movq	%rdi, %rbx		# rbx = m
	movq	%rsi, %r11		# r11 = n
	movq	%rdx, %r13		# r13 = A
	movq	%rcx, %r14		# r14 = s
	movq	%r8,  %r12		# r12 = q

	xorpd	%xmm0, %xmm0

	# -----------------------------------------------------------------
	# Step 1: s[0..m-1] = 0.0
	# -----------------------------------------------------------------
	movq	%r14, %rdx		# rdx = s
	movq	%rbx, %rax		# rax = m

Lzero_s:
	movsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rax
	jnz	Lzero_s

	# -----------------------------------------------------------------
	# Step 2: for i = 0 .. n-1
	# -----------------------------------------------------------------
	xorq	%r8, %r8		# i = 0

Louter:
	cmpq	%r11, %r8
	jge	Ldone

	# q[i] = 0.0
	movsd	%xmm0, (%r12,%r8,8)

	# Arow = &A[i*m]
	movq	%r8, %r10
	imulq	%rbx, %r10		# r10 = i*m
	leaq	(%r13,%r10,8), %r10	# r10 = &A[i*m]

	# r[i]
	movsd	(%r15,%r8,8), %xmm2	# xmm2 = r[i]
	unpcklpd %xmm2, %xmm2		# xmm2 = [r[i], r[i]] broadcast

	# qAcc vector = 0
	xorpd	%xmm1, %xmm1

	# ---- inner loop over j ----
	movq	%r10, %rdx		# rdx = Arow
	movq	%r14, %rbp		# rbp = s (for s updates inside loop)
	movq	%r9,  %rax		# rax = p
	xorq	%rcx, %rcx		# j = 0

	# 2-wide loop when m >= 2
	cmpq	$2, %rbx
	jl	Linner_tail

	movq	%rbx, %r10
	andq	$-2, %r10		# r10 = m & ~1  (length of vector part)

Linner2:
	movupd	(%rdx,%rcx,8), %xmm4	# xmm4 = [A[j], A[j+1]]

	# s[j],s[j+1] += r[i] * A[j..]
	movapd	%xmm4, %xmm5
	mulpd	%xmm2, %xmm5
	addpd	(%rbp,%rcx,8), %xmm5
	movupd	%xmm5, (%rbp,%rcx,8)

	# qAcc += A[j..] * p[j..]
	movupd	(%rax,%rcx,8), %xmm6
	mulpd	%xmm4, %xmm6
	addpd	%xmm6, %xmm1

	addq	$2, %rcx
	cmpq	%r10, %rcx
	jl	Linner2

Linner_tail:
	cmpq	%rbx, %rcx
	jge	Linner_done

Linner1:
	movsd	(%rdx,%rcx,8), %xmm4	# xmm4 = A[j]

	# s[j] += r[i]*A[j]
	movsd	%xmm4, %xmm5
	mulsd	%xmm2, %xmm5
	addsd	(%rbp,%rcx,8), %xmm5
	movsd	%xmm5, (%rbp,%rcx,8)

	# qAcc += A[j]*p[j]
	movsd	(%rax,%rcx,8), %xmm6
	mulsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm1

	incq	%rcx
	cmpq	%rbx, %rcx
	jl	Linner1

Linner_done:
	# horizontal sum of xmm1 = [q0, q1]
	movapd	%xmm1, %xmm4
	unpckhpd %xmm4, %xmm4
	addsd	%xmm4, %xmm1
	movsd	%xmm1, (%r12,%r8,8)	# q[i] = qAcc

	incq	%r8
	jmp	Louter

Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
